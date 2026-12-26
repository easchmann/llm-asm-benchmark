# cg.S
# double cg(long nx, long ny, long nz, long iters,
#            const double *b, double *x, double *work)
#
# System V AMD64 calling convention:
#   rdi = nx, rsi = ny, rdx = nz, rcx = iters, r8 = b, r9 = x
#   work (7th arg) passed on the stack.
#
# work layout: r array = work[0..n-1], p array = work[n..2n-1],
#              Ap array = work[2n..3n-1]
#
# Stack locals (relative to rsp after prologue), all 8 bytes each:
#   0  : nx
#   8  : ny
#   16 : nz
#   24 : n  (nx*ny*nz)
#   32 : b
#   40 : x
#   48 : r_ptr (work base)
#   56 : iters
#   64 : rr (current r.r, double)
#   72 : p_ptr
#   80 : Ap_ptr

        .text

# ---------------------------------------------------------------
# MATVEC: dst[idx] = 6*src[idx] - sum of existing neighbours
# Expects: %r12 = src base pointer, %r13 = dst base pointer
# Clobbers: rax,rbx,rcx,rdx,rbp,r8,r9,r10,r11,r12,r13,r14,r15,
#           xmm0,xmm1,xmm15
# ---------------------------------------------------------------
.macro MATVEC
        mov     8(%rsp), %rcx          # ny
        mov     16(%rsp), %rdx         # nz
        mov     0(%rsp), %rax          # nx
        lea     -1(%rax), %rbx         # nxm1
        lea     -1(%rcx), %rbp         # nym1
        lea     -1(%rdx), %r15         # nzm1
        mov     %rdx, %r8
        shl     $3, %r8                # strideJ = nz*8
        mov     %rcx, %r9
        imul    %rdx, %r9
        shl     $3, %r9                # strideI = ny*nz*8
        mov     $0x4018000000000000, %rax
        movq    %rax, %xmm15           # 6.0
        xor     %r10, %r10             # i = 0
MV_I\@:
        cmp     %rbx, %r10
        jg      MV_IEND\@
        xor     %r11, %r11             # j = 0
MV_J\@:
        cmp     %rbp, %r11
        jg      MV_JEND\@
        xor     %r14, %r14             # k = 0
MV_K\@:
        cmp     %r15, %r14
        jg      MV_KEND\@
        movsd   (%r12), %xmm0
        mulsd   %xmm15, %xmm0
        test    %r14, %r14
        jz      MV_SK1\@
        movsd   -8(%r12), %xmm1
        subsd   %xmm1, %xmm0
MV_SK1\@:
        cmp     %r15, %r14
        je      MV_SK2\@
        movsd   8(%r12), %xmm1
        subsd   %xmm1, %xmm0
MV_SK2\@:
        test    %r11, %r11
        jz      MV_SK3\@
        mov     %r12, %rdx
        sub     %r8, %rdx
        movsd   (%rdx), %xmm1
        subsd   %xmm1, %xmm0
MV_SK3\@:
        cmp     %rbp, %r11
        je      MV_SK4\@
        mov     %r12, %rdx
        add     %r8, %rdx
        movsd   (%rdx), %xmm1
        subsd   %xmm1, %xmm0
MV_SK4\@:
        test    %r10, %r10
        jz      MV_SK5\@
        mov     %r12, %rdx
        sub     %r9, %rdx
        movsd   (%rdx), %xmm1
        subsd   %xmm1, %xmm0
MV_SK5\@:
        cmp     %rbx, %r10
        je      MV_SK6\@
        mov     %r12, %rdx
        add     %r9, %rdx
        movsd   (%rdx), %xmm1
        subsd   %xmm1, %xmm0
MV_SK6\@:
        movsd   %xmm0, (%r13)
        add     $8, %r12
        add     $8, %r13
        inc     %r14
        jmp     MV_K\@
MV_KEND\@:
        inc     %r11
        jmp     MV_J\@
MV_JEND\@:
        inc     %r10
        jmp     MV_I\@
MV_IEND\@:
.endm

# ---------------------------------------------------------------
# DOT: xmm0 = sum( A[i]*B[i] ), A in %r12, B in %r13, length n (24(%rsp))
# Clobbers: rcx,r12,r13,xmm0,xmm1,xmm2
# ---------------------------------------------------------------
.macro DOT
        mov     24(%rsp), %rcx
        xorpd   %xmm0, %xmm0
        test    %rcx, %rcx
        jz      DOT_END\@
DOT_LOOP\@:
        movsd   (%r12), %xmm1
        movsd   (%r13), %xmm2
        mulsd   %xmm2, %xmm1
        addsd   %xmm1, %xmm0
        add     $8, %r12
        add     $8, %r13
        dec     %rcx
        jnz     DOT_LOOP\@
DOT_END\@:
.endm

# ---------------------------------------------------------------
# AXPY: Y[i] += alpha * X[i]; X=%r12 (read), Y=%r13 (read/write), alpha=xmm8
# Clobbers: rcx,r12,r13,xmm0,xmm1
# ---------------------------------------------------------------
.macro AXPY
        mov     24(%rsp), %rcx
        test    %rcx, %rcx
        jz      AXPY_END\@
AXPY_LOOP\@:
        movsd   (%r12), %xmm0
        mulsd   %xmm8, %xmm0
        movsd   (%r13), %xmm1
        addsd   %xmm0, %xmm1
        movsd   %xmm1, (%r13)
        add     $8, %r12
        add     $8, %r13
        dec     %rcx
        jnz     AXPY_LOOP\@
AXPY_END\@:
.endm

# ---------------------------------------------------------------
# AXMY: Y[i] -= alpha * X[i]; X=%r12 (read), Y=%r13 (read/write), alpha=xmm8
# Clobbers: rcx,r12,r13,xmm0,xmm1
# ---------------------------------------------------------------
.macro AXMY
        mov     24(%rsp), %rcx
        test    %rcx, %rcx
        jz      AXMY_END\@
AXMY_LOOP\@:
        movsd   (%r12), %xmm0
        mulsd   %xmm8, %xmm0
        movsd   (%r13), %xmm1
        subsd   %xmm0, %xmm1
        movsd   %xmm1, (%r13)
        add     $8, %r12
        add     $8, %r13
        dec     %rcx
        jnz     AXMY_LOOP\@
AXMY_END\@:
.endm

# ---------------------------------------------------------------
# XPBY: Y[i] = X[i] + beta*Y[i]; X=%r12 (read), Y=%r13 (read/write), beta=xmm9
# Clobbers: rcx,r12,r13,xmm0,xmm1
# ---------------------------------------------------------------
.macro XPBY
        mov     24(%rsp), %rcx
        test    %rcx, %rcx
        jz      XPBY_END\@
XPBY_LOOP\@:
        movsd   (%r13), %xmm0
        mulsd   %xmm9, %xmm0
        movsd   (%r12), %xmm1
        addsd   %xmm1, %xmm0
        movsd   %xmm0, (%r13)
        add     $8, %r12
        add     $8, %r13
        dec     %rcx
        jnz     XPBY_LOOP\@
XPBY_END\@:
.endm

        .globl cg
        .type cg,@function
cg:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        mov     56(%rsp), %r10         # work pointer (7th arg)

        sub     $96, %rsp

        mov     %rdi, 0(%rsp)          # nx
        mov     %rsi, 8(%rsp)          # ny
        mov     %rdx, 16(%rsp)         # nz

        mov     %rdi, %rax
        imul    %rsi, %rax
        imul    %rdx, %rax
        mov     %rax, 24(%rsp)         # n

        mov     %r8, 32(%rsp)          # b
        mov     %r9, 40(%rsp)          # x
        mov     %r10, 48(%rsp)         # r_ptr (work base)
        mov     %rcx, 56(%rsp)         # iters

        mov     48(%rsp), %rax
        mov     24(%rsp), %rdx
        lea     (%rax,%rdx,8), %rsi
        mov     %rsi, 72(%rsp)         # p_ptr
        lea     (%rsi,%rdx,8), %rdi
        mov     %rdi, 80(%rsp)         # Ap_ptr

        # ---- Step 1: Ap(temp) = A * x ----
        mov     40(%rsp), %r12
        mov     80(%rsp), %r13
        MATVEC

        # ---- Step 2: r = b - Ap(temp) ----
        mov     32(%rsp), %r12
        mov     80(%rsp), %r13
        mov     48(%rsp), %r15
        mov     24(%rsp), %rcx
        test    %rcx, %rcx
        jz      S2_END
S2_LOOP:
        movsd   (%r12), %xmm0
        movsd   (%r13), %xmm1
        subsd   %xmm1, %xmm0
        movsd   %xmm0, (%r15)
        add     $8, %r12
        add     $8, %r13
        add     $8, %r15
        dec     %rcx
        jnz     S2_LOOP
S2_END:

        # ---- Step 3: p = r ----
        mov     48(%rsp), %r12
        mov     72(%rsp), %r13
        mov     24(%rsp), %rcx
        test    %rcx, %rcx
        jz      S3_END
S3_LOOP:
        movsd   (%r12), %xmm0
        movsd   %xmm0, (%r13)
        add     $8, %r12
        add     $8, %r13
        dec     %rcx
        jnz     S3_LOOP
S3_END:

        # ---- Step 4: rr = dot(r,r) ----
        mov     48(%rsp), %r12
        mov     48(%rsp), %r13
        DOT
        movsd   %xmm0, 64(%rsp)

        # ---- iteration loop ----
        mov     56(%rsp), %rdi
ITER_TOP:
        test    %rdi, %rdi
        jz      ITER_DONE

        # Ap = A * p
        mov     72(%rsp), %r12
        mov     80(%rsp), %r13
        MATVEC

        # pAp = dot(p, Ap)
        mov     72(%rsp), %r12
        mov     80(%rsp), %r13
        DOT
        movsd   64(%rsp), %xmm8
        divsd   %xmm0, %xmm8            # xmm8 = alpha = rr/pAp

        # x += alpha * p
        mov     72(%rsp), %r12
        mov     40(%rsp), %r13
        AXPY

        # r -= alpha * Ap
        mov     80(%rsp), %r12
        mov     48(%rsp), %r13
        AXMY

        # rr_new = dot(r,r)
        mov     48(%rsp), %r12
        mov     48(%rsp), %r13
        DOT
        movsd   %xmm0, %xmm10            # keep rr_new aside
        movsd   64(%rsp), %xmm1          # rr_old
        divsd   %xmm1, %xmm0             # xmm0 = beta = rr_new/rr_old
        movsd   %xmm0, %xmm9
        movsd   %xmm10, 64(%rsp)         # rr = rr_new

        # p = r + beta*p
        mov     48(%rsp), %r12
        mov     72(%rsp), %r13
        XPBY

        dec     %rdi
        jmp     ITER_TOP
ITER_DONE:

        movsd   64(%rsp), %xmm0

        add     $96, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret
        .size cg, .-cg
