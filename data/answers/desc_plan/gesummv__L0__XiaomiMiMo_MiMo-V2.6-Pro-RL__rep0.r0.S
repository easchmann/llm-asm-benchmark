# gesummv — x86-64 System V, GNU assembler (AT&T syntax)
# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B,
#              double *tmp, const double *x, double *y)
#
# A, B: n x n matrices, row-major (element (i,j) at i*n + j)
# tmp, x, y: n elements   (tmp is scratch, y is output only)

        .text
        .globl  gesummv
        .type   gesummv, @function
gesummv:
        pushq   %r14
        pushq   %r13
        pushq   %r12
        pushq   %rbx

        # keep alpha / beta for every row
        vmovapd %xmm0, %xmm14                # alpha
        vmovapd %xmm1, %xmm15                # beta

        movq    %rsi, %r12                   # r12 = walking pointer into A row
        movq    %rdx, %r13                   # r13 = walking pointer into B row
        # rcx = tmp, r8 = x, r9 = y (kept)

        movq    %rdi, %rbx                   # rbx = n
        movq    %rdi, %r10
        salq    $3, %r10                     # r10 = 8*n  (row stride in bytes)
        andq    $-8, %rdi                    # rdi  = n8 = n & ~7
        movq    %rbx, %rsi
        andq    $-4, %rsi                    # rsi  = n4 = n & ~3

        xorq    %r14, %r14                   # i = 0

# ------------------------------------------------------------------ rows
.Lrow:
        cmpq    %rbx, %r14
        jae     .Ldone

        vxorpd  %ymm6, %ymm6, %ymm6          # acc A , lanes 0..3
        vxorpd  %ymm7, %ymm7, %ymm7          # acc A , lanes 4..7
        vxorpd  %ymm8, %ymm8, %ymm8          # acc B , lanes 0..3
        vxorpd  %ymm9, %ymm9, %ymm9          # acc B , lanes 4..7
        vxorpd  %ymm12, %ymm12, %ymm12       # scalar acc B (tail columns)
        vxorpd  %ymm13, %ymm13, %ymm13       # scalar acc A (tail columns)

        xorq    %r11, %r11                   # j = 0

# ------------------------------------------- phase 1: 8 columns / iteration
        cmpq    %rdi, %r11
        jae     .Lphase2
.Lloop8:
        vmovupd (%r12,%r11,8), %ymm0         # A[j..j+3]
        vmovupd 32(%r12,%r11,8), %ymm3       # A[j+4..j+7]
        vmovupd (%r8,%r11,8), %ymm1          # x[j..j+3]
        vmovupd 32(%r8,%r11,8), %ymm4        # x[j+4..j+7]
        vmovupd (%r13,%r11,8), %ymm2         # B[j..j+3]
        vmovupd 32(%r13,%r11,8), %ymm5       # B[j+4..j+7]

        vmulpd  %ymm1, %ymm0, %ymm10
        vaddpd  %ymm10, %ymm6, %ymm6
        vmulpd  %ymm4, %ymm3, %ymm11
        vaddpd  %ymm11, %ymm7, %ymm7
        vmulpd  %ymm1, %ymm2, %ymm10
        vaddpd  %ymm10, %ymm8, %ymm8
        vmulpd  %ymm4, %ymm5, %ymm11
        vaddpd  %ymm11, %ymm9, %ymm9

        addq    $8, %r11
        cmpq    %rdi, %r11
        jb      .Lloop8

# ------------------------------------------- phase 2: up to one 4-wide step
.Lphase2:
        cmpq    %rsi, %r11
        jae     .Lphase3
        vmovupd (%r12,%r11,8), %ymm0         # A[j..j+3]
        vmovupd (%r8,%r11,8), %ymm1          # x[j..j+3]
        vmovupd (%r13,%r11,8), %ymm2         # B[j..j+3]

        vmulpd  %ymm1, %ymm0, %ymm10
        vaddpd  %ymm10, %ymm6, %ymm6
        vmulpd  %ymm1, %ymm2, %ymm10
        vaddpd  %ymm10, %ymm8, %ymm8

        addq    $4, %r11

# ------------------------------------------- phase 3: 0..3 scalar columns
.Lphase3:
        cmpq    %rbx, %r11
        jae     .Lreduce
.Lloop1:
        vmovsd  (%r12,%r11,8), %xmm10        # A[j]
        vmovsd  (%r8,%r11,8), %xmm11         # x[j]
        vmovsd  (%r13,%r11,8), %xmm0         # B[j]

        vmulsd  %xmm11, %xmm10, %xmm10
        vaddsd  %xmm10, %xmm13, %xmm13
        vmulsd  %xmm11, %xmm0, %xmm0
        vaddsd  %xmm0, %xmm12, %xmm12

        addq    $1, %r11
        cmpq    %rbx, %r11
        jb      .Lloop1

# ------------------------------- reduce, combine, store
.Lreduce:
        vaddpd  %ymm7, %ymm6, %ymm6          # A: fold the two 256-bit halves
        vaddpd  %ymm9, %ymm8, %ymm8          # B: fold the two 256-bit halves

        vextractf128 $1, %ymm6, %xmm10
        vaddpd  %xmm6, %xmm10, %xmm10        # [a0+a2 , a1+a3]
        vpermilpd $1, %xmm10, %xmm11         # [a1+a3 , a0+a2]
        vaddsd  %xmm11, %xmm10, %xmm10       # sum of the 4 lanes
        vaddsd  %xmm13, %xmm10, %xmm10       # + scalar tail  -> sA

        vextractf128 $1, %ymm8, %xmm11
        vaddpd  %xmm8, %xmm11, %xmm11        # [b0+b2 , b1+b3]
        vpermilpd $1, %xmm11, %xmm0          # [b1+b3 , b0+b2]
        vaddsd  %xmm0, %xmm11, %xmm11
        vaddsd  %xmm12, %xmm11, %xmm11       # + scalar tail  -> sB

        vmovsd  %xmm10, (%rcx,%r14,8)        # tmp[i] = sA

        vmulsd  %xmm14, %xmm10, %xmm0        # alpha * sA
        vmulsd  %xmm15, %xmm11, %xmm10       # beta  * sB
        vaddsd  %xmm10, %xmm0, %xmm0
        vmovsd  %xmm0, (%r9,%r14,8)          # y[i] = alpha*tmp[i] + beta*y[i]

        addq    %r10, %r12                   # next row of A
        addq    %r10, %r13                   # next row of B
        addq    $1, %r14
        jmp     .Lrow

# ------------------------------------------------------------------ epilogue
.Ldone:
        popq    %rbx
        popq    %r12
        popq    %r13
        popq    %r14
        ret

        .size   gesummv, .-gesummv

        .section .note.GNU-stack,"",@progbits
