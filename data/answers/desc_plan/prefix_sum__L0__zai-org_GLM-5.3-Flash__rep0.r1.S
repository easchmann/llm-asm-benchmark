# prefix_sum(long n, const long *a, long *out)
# System V AMD64: rdi = n, rsi = a, rdx = out
# Computes out[i] = a[0] + ... + a[i] for i = 0..n-1.
# AVX2 implementation: vectorized in blocks of 4 elements (Hillis-Steele
# in-register 64-bit scan), scalar tail for n % 4 leftover elements.

        .text
        .globl prefix_sum
        .type  prefix_sum, @function
prefix_sum:
        # callee-saved register used: rbx (block count)
        push %rbx

        # rcx = n & 3   (tail element count, 0..3)
        mov  %rdi, %rcx
        and  $3,    %ecx

        # rbx = n >> 2  (number of full 4-element blocks; n >= 1 so this is fine)
        mov  %rdi, %rbx
        shr  $2,    %rbx

        # ymm0 = zero constant, ymm4 = broadcast running total (starts at 0)
        vpxor %xmm0, %xmm0, %xmm0
        vpxor %xmm4, %xmm4, %xmm4

        # vector loop guard: skip entirely when n < 4
        test %rbx, %rbx
        jz   .Ltail

.Lvec_loop:
        # load a[4j..4j+3] (unaligned; no alignment guarantee)
        vmovdqu (%rsi), %ymm1

        # ymm2 = [a0, a0, a1, a2]  (vpermq imm 0x90: q0=q0, q1=q0, q2=q1, q3=q2)
        vpermq  $0x90, %ymm1, %ymm2
        # zero lane 0: ymm2 = [0, a0, a1, a2]
        vpblendd $0x01, %ymm0, %ymm2, %ymm2
        # step-1 scan: ymm1 = [a0, a0+a1, a1+a2, a2+a3]
        vpaddq  %ymm2, %ymm1, %ymm1

        # ymm3 = [s1_0, s1_0, s1_0, s1_1]  (vpermq imm 0x40)
        vpermq  $0x40, %ymm1, %ymm3
        # zero the LOWER two qwords (32-bit lanes 0..3): ymm3 = [0, 0, s1_0, s1_1]
        vpblendd $0x0F, %ymm0, %ymm3, %ymm3
        # complete in-block inclusive scan:
        # ymm1 = [a0, a0+a1, a0+a1+a2, a0+a1+a2+a3]
        #   lane2 = s1_2 + s1_0 = (a1+a2) + a0
        #   lane3 = s1_3 + s1_1 = (a2+a3) + (a0+a1)
        vpaddq  %ymm3, %ymm1, %ymm1

        # add broadcast running total from previous blocks
        vpaddq  %ymm4, %ymm1, %ymm1

        # store out[4j..4j+3]
        vmovdqu %ymm1, (%rdx)

        # new broadcast running total = final lane 3 (this block's total)
        vpermq  $0xFF, %ymm1, %ymm4

        add  $32, %rsi
        add  $32, %rdx
        dec  %rbx
        jnz  .Lvec_loop

.Ltail:
        # extract running total (sum of all elements processed so far)
        vmovq %xmm4, %rax

        # scalar tail loop: rcx = n & 3 iterations (also handles n = 1..3 alone,
        # since rax starts at 0 when the vector loop never ran)
        test %rcx, %rcx
        jz   .Ldone
.Lscalar_loop:
        add  (%rsi), %rax          # s += a[i]
        mov  %rax, (%rdx)          # out[i] = s
        add  $8, %rsi
        add  $8, %rdx
        dec  %rcx
        jnz  .Lscalar_loop

.Ldone:
        vzeroupper                 # avoid AVX/SSE transition penalty
        pop  %rbx
        ret
        .size prefix_sum, .-prefix_sum
