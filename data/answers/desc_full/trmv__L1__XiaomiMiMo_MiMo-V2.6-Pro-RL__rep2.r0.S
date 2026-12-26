#
#   void trmv(long n, const double *L, const double *x, double *y);
#
#   Lower triangular matrix-vector product, row-major storage:
#       y[i] = sum_{j=0..i} L[i*n + j] * x[j]
#
#   Linux System V AMD64:   rdi = n, rsi = L, rdx = x, rcx = y
#
#   Only AVX (128/256-bit FP) instructions are used, so no AVX-512 and no
#   AVX2-only instructions are required.  All vector loads are unaligned
#   (vmovupd / vmovsd) since row alignment depends on n at run time.
#   Exactly the first (i+1) entries of row i are touched, so nothing outside
#   the declared lower triangle is read and no out-of-bounds access occurs.
#
        .text
        .p2align 4
        .globl  trmv
        .type   trmv, @function
trmv:
        testq   %rdi, %rdi
        jle     .Ldone

        leaq    (,%rdi,8), %r9          # r9 = row pitch in bytes (8*n)
        movl    $1, %r8d                # r8 = k = i+1 : elements in row i

# ---- outer loop: one iteration per row ---------------------------------
.Lrow:
        movq    %rsi, %r10              # cursor through row i of L
        movq    %rdx, %r11              # cursor through x
        movq    %r8, %rax               # elements still to handle in this row
        vxorpd  %ymm0, %ymm0, %ymm0     # accumulator A
        vxorpd  %ymm1, %ymm1, %ymm1     # accumulator B

        cmpq    $8, %rax
        jb      .Lvec4

# ---- main vector loop: 8 elements (2 x 4 doubles) per iteration ---------
.Lvec8:
        vmovupd (%r10), %ymm2
        vmovupd 32(%r10), %ymm3
        vmovupd (%r11), %ymm4
        vmovupd 32(%r11), %ymm5
        vmulpd  %ymm4, %ymm2, %ymm2
        vmulpd  %ymm5, %ymm3, %ymm3
        vaddpd  %ymm2, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm1, %ymm1
        addq    $64, %r10
        addq    $64, %r11
        subq    $8, %rax
        cmpq    $8, %rax
        jae     .Lvec8

# ---- one optional 4-wide vector block ----------------------------------
.Lvec4:
        cmpq    $4, %rax
        jb      .Lred
        vmovupd (%r10), %ymm2
        vmovupd (%r11), %ymm3
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        addq    $32, %r10
        addq    $32, %r11
        subq    $4, %rax

# ---- reduce the four lanes into lane 0 of xmm0 -------------------------
.Lred:
        vaddpd  %ymm1, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm1   # [a2 a3]
        vaddpd  %xmm1, %xmm0, %xmm0     # [a0+a2  a1+a3]
        vunpckhpd %xmm0, %xmm0, %xmm1   # [a1+a3  a1+a3]
        vaddsd  %xmm1, %xmm0, %xmm0     # full 4-way sum in lane 0

# ---- scalar tail: 0 .. 3 remaining elements ---------------------------
        testq   %rax, %rax
        jz      .Lstore
.Ltail:
        vmovsd  (%r10), %xmm1
        vmulsd  (%r11), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        addq    $8, %r10
        addq    $8, %r11
        decq    %rax
        jnz     .Ltail

# ---- store y[i] and advance to the next row ---------------------------
.Lstore:
        vmovsd  %xmm0, (%rcx)           # y[i] = sum
        addq    $8, %rcx                # next y element
        addq    %r9, %rsi               # next row of L (pitch = 8*n)
        incq    %r8                     # that row is one element longer
        decq    %rdi                    # one row done
        jnz     .Lrow

.Ldone:
        vzeroupper
        ret
        .size   trmv, .-trmv

        .section .note.GNU-stack,"",@progbits
