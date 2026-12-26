    .text
    .globl  prefix_sum
    .type   prefix_sum, @function

# void prefix_sum(long n, const long *a, long *out)
#   rdi = n, rsi = a, rdx = out

prefix_sum:
    vpxor   %xmm2, %xmm2, %xmm2        # running carry s = 0 (kept in low qword of xmm2)
    vpxor   %xmm4, %xmm4, %xmm4        # all-zero register used by the blend below

    mov     %rdi, %rcx
    shr     $2, %rcx                   # rcx = number of full 4-element blocks
    je      .Ltail_setup

    .p2align 4
.Lvec_loop:
    vmovdqu (%rsi), %ymm0              # ymm0 = [x0, x1, x2, x3]
    vpslldq $8, %ymm0, %ymm1           # [0, x0, 0, x2]  (shift each 128-bit lane)
    vpaddq  %ymm1, %ymm0, %ymm0        # [x0, x0+x1, x2, x2+x3]
    vpermq  $0x55, %ymm0, %ymm1        # broadcast lane 1 (= x0+x1) to all lanes
    vpblendd $0xF0, %ymm1, %ymm4, %ymm1  # [0, 0, x0+x1, x0+x1]
    vpaddq  %ymm1, %ymm0, %ymm0        # [x0, x0+x1, x0+x1+x2, x0+x1+x2+x3]
    vpbroadcastq %xmm2, %ymm1          # broadcast carry s to all 4 lanes
    vpaddq  %ymm1, %ymm0, %ymm0        # full prefix sums for this block
    vmovdqu %ymm0, (%rdx)
    vpermq  $0xFF, %ymm0, %ymm2        # new carry = lane 3 of the result
    add     $32, %rsi
    add     $32, %rdx
    dec     %rcx
    jne     .Lvec_loop

.Ltail_setup:
    and     $3, %rdi                   # leftover elements (0..3)
    je      .Ldone
    vmovq   %xmm2, %rax                # scalar carry

    .p2align 4
.Ltail_loop:
    add     (%rsi), %rax               # s += a[i]
    mov     %rax, (%rdx)               # out[i] = s
    add     $8, %rsi
    add     $8, %rdx
    dec     %rdi
    jne     .Ltail_loop

.Ldone:
    vzeroupper
    ret

    .size   prefix_sum, .-prefix_sum
    .section .note.GNU-stack,"",@progbits
