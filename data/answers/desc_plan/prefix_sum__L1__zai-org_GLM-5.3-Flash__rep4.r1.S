# void prefix_sum(long n, const long *a, long *out)
# x86-64, GNU assembler, AT&T syntax, System V, AVX2
#
# out[i] = a[0] + a[1] + ... + a[i]
#
# rdi = n (>= 1), rsi = a, rdx = out
# Working registers:
#   rsi: running source pointer
#   rdx: running destination pointer
#   rcx: full 4-element block counter (= n >> 2)
#   r8 : tail element counter (= n & 3)
#   rax: scalar carry (prefix sum up to current block boundary)
#   ymm0: current 4-element block / in-block inclusive prefix
#   ymm1: broadcast incoming carry
#   ymm2: zero vector for vpblendd
#   ymm3: scan scratch
#
# All registers used are caller-saved; no stack frame needed; no calls.

    .section .text
    .globl prefix_sum
    .type  prefix_sum, @function

prefix_sum:
    xorl    %eax, %eax              # rax = 0  (scalar carry s = 0)
    movq    %rdi, %rcx              # rcx = n
    shrq    $2, %rcx                # rcx = blocks = n >> 2
    movq    %rdi, %r8               # r8 = n
    andq    $3, %r8                 # r8 = rem = n & 3
    vpxor   %ymm2, %ymm2, %ymm2     # ymm2 = 0 (for the blends)

    # ---- phase a: vector loop over full 4-element blocks ----
    testq   %rcx, %rcx              # blocks == 0 -> skip
    je      .Lscalar

.Lvec:
    vmovdqu (%rsi), %ymm0           # ymm0 = [a0, a1, a2, a3]

    # Step 1 of the Hillis-Steele scan:
    #   shifted = [0, a0, a1, a2]
    #   ymm0    = ymm0 + shifted = [a0, a0+a1, a1+a2, a2+a3]
    #
    # vpblendd semantics: dword i of dst = (imm8 bit i ? src2 : src1),
    # where in AT&T syntax src2 is the first source operand and src1 the
    # second.  Here src2 = ymm3 (shifted values), src1 = ymm2 (zero), so
    # CLEAR bits select the zero vector.  Zero qword 0 = dwords 0..1 ->
    # mask bits 0..1 clear, bits 2..7 set: 0xFC.
    vpermq  $0x90, %ymm0, %ymm3     # [q0, q0, q1, q2] = [a0, a0, a1, a2]
    vpblendd $0xFC, %ymm3, %ymm2, %ymm3   # zero dwords 0-1 -> [0, a0, a1, a2]
    vpaddq  %ymm3, %ymm0, %ymm0     # partial prefix, 1 step

    # Step 2:
    #   shifted = [0, 0, x0, x1]
    #   ymm0    = ymm0 + shifted = full in-block prefix sums
    # Zero qwords 0 and 1 = dwords 0..3 -> mask bits 0..3 clear,
    # bits 4..7 set: 0xF0.
    vpermq  $0x40, %ymm0, %ymm3     # [q0, q0, q0, q1] of the partial prefix
    vpblendd $0xF0, %ymm3, %ymm2, %ymm3   # zero dwords 0-3 -> [0, 0, x0, x1]
    vpaddq  %ymm3, %ymm0, %ymm0     # in-block inclusive prefix

    # Add the global carry from all previous blocks into every lane.
    vmovq   %rax, %xmm1
    vpbroadcastq %xmm1, %ymm1       # ymm1 = [s, s, s, s]
    vpaddq  %ymm1, %ymm0, %ymm0     # global prefix sums for this block

    vmovdqu %ymm0, (%rdx)           # store block (unaligned, out unknown align)

    # Update scalar carry with the block's last element (its true total),
    # read with a plain 64-bit load before advancing the pointers.
    addq    24(%rsi), %rax          # s += a[block_last]
    addq    $32, %rsi               # advance source
    addq    $32, %rdx               # advance destination
    subq    $1, %rcx
    jne     .Lvec

    # ---- phase b: scalar remainder loop over n & 3 elements ----
.Lscalar:
    testl   %r8d, %r8d              # rem == 0 -> skip
    je      .Ldone

.Lsloop:
    addq    (%rsi), %rax            # s += a[i]
    movq    %rax, (%rdx)            # out[i] = s
    addq    $8, %rsi
    addq    $8, %rdx
    subl    $1, %r8d
    jne     .Lsloop

.Ldone:
    vzeroupper
    ret

    .size prefix_sum, .-prefix_sum
