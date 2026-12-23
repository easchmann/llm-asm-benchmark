# trmv: y = L * x for a lower-triangular n x n matrix L (row-major, upper
# triangle ignored), x and y length-n vectors.
#
# void trmv(long n, const double *L, const double *x, double *y);
#   %rdi = n, %rsi = L, %rdx = x, %rcx = y   (System V AMD64)
#
# row i:  y[i] = sum_{j=0..i} L[i*n + j] * x[j]
#
# The inner (j) dimension is vectorised with AVX 256-bit doubles (4 lanes),
# unrolled by 2 (8 doubles / iteration) with two lane accumulators.
# Per row of length m = i+1:
#   K = m >> 2   full 4-double vector blocks
#   S = K >> 1   8-double unrolled iterations
#   T = m & 3    scalar tail of 0..3 terms
#   8*S + 4*(K&1) + T = m   (exact cover)

        .text
        .globl  trmv
        .type   trmv, @function
        .p2align 4
trmv:
        pushq   %rbx                    # callee-saved
        pushq   %r12
        pushq   %r13
        pushq   %r14

        movq    %rdi, %rbx              # %rbx  = n (kept for the whole run)
        movq    %rsi, %r13              # %r13  = L row-base = &L[i*n]
        movq    %rdx, %r12              # %r12  = x base (= &x[0])
        movq    %rcx, %r14              # %r14  = y pointer = &y[i]

        testq   %rbx, %rbx              # n <= 0 -> nothing to do (n >= 1 given)
        jle     .Ldone

        xorl    %edi, %edi              # %rdi = i = 0 (outer row index)

# ------------------------------------------------------------------ rows
        .p2align 4
.Lrow:
        leaq    1(%rdi), %rax           # %rax = m = i+1  (terms in this row)
        movq    %rax, %rcx
        shrq    $2, %rcx                # %rcx = K = m >> 2
        movq    %rcx, %r8
        shrq    $1, %r8                 # %r8  = S = K >> 1
        movq    %rax, %r9
        andq    $3, %r9                 # %r9  = T = m & 3

        movq    %r13, %rsi              # %rsi = walking pointer into the row of L
        movq    %r12, %rdx              # %rdx = walking pointer into x

        vxorpd  %ymm0, %ymm0, %ymm0     # lane accumulators
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %xmm6, %xmm6, %xmm6     # scalar tail sum

# --- Phase A: unrolled vector loop, S iterations of 8 doubles ------------
        testq   %r8, %r8
        jz      .LphaseB
        .p2align 4
.LphaseA:
        vmovupd 0(%rsi), %ymm3          # L[i, 8k .. 8k+3]
        vmovupd 0(%rdx), %ymm4          # x[8k .. 8k+3]
        vmulpd  %ymm4, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm0, %ymm0     # acc0 += ...

        vmovupd 32(%rsi), %ymm3         # L[i, 8k+4 .. 8k+7]
        vmovupd 32(%rdx), %ymm4         # x[8k+4 .. 8k+7]
        vmulpd  %ymm4, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm1, %ymm1     # acc1 += ...

        addq    $64, %rsi               # 8 doubles further along the row
        addq    $64, %rdx               # 8 doubles further along x
        decq    %r8
        jnz     .LphaseA

# --- Phase B: one extra 4-double block when K is odd --------------------
.LphaseB:
        testb   $1, %cl                 # K odd?
        jz      .LphaseC
        vmovupd 0(%rsi), %ymm3          # L[i, 8S .. 8S+3]
        vmovupd 0(%rdx), %ymm4          # x[8S .. 8S+3]
        vmulpd  %ymm4, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm2, %ymm2     # acc2 += ...
        addq    $32, %rsi
        addq    $32, %rdx

# --- Phase C: scalar tail, T = 0..3 terms ------------------------------
.LphaseC:
        testq   %r9, %r9
        jz      .Lreduce
        .p2align 4
.Lctail:
        vmovsd  0(%rsi), %xmm3          # L[i, j]
        vmovsd  0(%rdx), %xmm4          # x[j]
        vmulsd  %xmm4, %xmm3, %xmm3
        vaddsd  %xmm3, %xmm6, %xmm6
        addq    $8, %rsi
        addq    $8, %rdx
        decq    %r9
        jnz     .Lctail

# --- reduce the 4 lanes, add the tail, store y[i] ----------------------
.Lreduce:
        vaddpd  %ymm1, %ymm0, %ymm0     # acc0 += acc1
        vaddpd  %ymm2, %ymm0, %ymm0     # acc0 += acc2
        vextractf128 $1, %ymm0, %xmm3   # high 128 bits
        vaddpd  %xmm3, %xmm0, %xmm0     # two pairs remain
        vunpckhpd %xmm0, %xmm0, %xmm4   # xmm4[0] = xmm0[1]
        vaddsd  %xmm4, %xmm0, %xmm0     # full 4-lane sum
        vaddsd  %xmm6, %xmm0, %xmm0     # plus scalar tail
        vmovsd  %xmm0, (%r14)           # y[i] = result

        addq    $8, %r14                # &y[i+1]
        leaq    (%r13, %rbx, 8), %r13   # next row: L row base += 8*n
        incq    %rdi                    # i++
        cmpq    %rbx, %rdi
        jb      .Lrow

.Ldone:
        vzeroupper
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   trmv, .-trmv
        .section .note.GNU-stack,"",@progbits
