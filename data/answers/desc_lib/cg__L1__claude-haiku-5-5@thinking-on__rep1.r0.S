# double cg(long nx, long ny, long nz, long iters,
#           const double *b, double *x, double *work)
#
# System V AMD64, GNU as, AT&T syntax.
# Uses only SSE2 scalar instructions and integer registers rax, rbx,
# rcx, rdx, rsi, rdi, r8-r11. Makes no calls.
#
# work layout (N = nx*ny*nz):
#   r = work[0 .. N)
#   p = work[N .. 2N)
#   q = work[2N .. 3N)

        .text

# ---------------------------------------------------------------
# APPLY_A srcoff, dstoff
#   dst[idx] = 6*src[idx] - sum of src over in-grid neighbours
#   Uses frame slots (relative to rsp):
#     0: nx, 8: ny, 16: nz, 72: N, 80: ny*nz,
#     104: nx-1, 112: ny-1, 120: nz-1
#   Clobbers rax, rdx, rsi, rdi, r8, r9, r10, xmm0, xmm1.
# ---------------------------------------------------------------
        .macro APPLY_A srcoff, dstoff
        mov     \srcoff(%rsp), %rsi
        mov     \dstoff(%rsp), %rdi
        xorl    %r8d, %r8d                  # i = 0
.Li\@:
        xorl    %r9d, %r9d                  # j = 0
.Lj\@:
        xorl    %r10d, %r10d                # k = 0
.Lk\@:
        mov     %r8, %rax
        imulq   8(%rsp), %rax               # i*ny
        add     %r9, %rax                   # i*ny + j
        imulq   16(%rsp), %rax              # (i*ny + j)*nz
        add     %r10, %rax                  # idx

        movsd   cg_six(%rip), %xmm0
        mulsd   (%rsi,%rax,8), %xmm0        # 6*u[idx]

        # neighbour i-1 (stride ny*nz)
        test    %r8, %r8
        jz      .Lsa\@
        mov     %rax, %rdx
        sub     80(%rsp), %rdx
        movsd   (%rsi,%rdx,8), %xmm1
        subsd   %xmm1, %xmm0
.Lsa\@:
        # neighbour i+1
        cmp     104(%rsp), %r8
        jge     .Lsb\@
        mov     %rax, %rdx
        add     80(%rsp), %rdx
        movsd   (%rsi,%rdx,8), %xmm1
        subsd   %xmm1, %xmm0
.Lsb\@:
        # neighbour j-1 (stride nz)
        test    %r9, %r9
        jz      .Lsc\@
        mov     %rax, %rdx
        sub     16(%rsp), %rdx
        movsd   (%rsi,%rdx,8), %xmm1
        subsd   %xmm1, %xmm0
.Lsc\@:
        # neighbour j+1
        cmp     112(%rsp), %r9
        jge     .Lsd\@
        mov     %rax, %rdx
        add     16(%rsp), %rdx
        movsd   (%rsi,%rdx,8), %xmm1
        subsd   %xmm1, %xmm0
.Lsd\@:
        # neighbour k-1 (stride 1)
        test    %r10, %r10
        jz      .Lse\@
        mov     %rax, %rdx
        sub     $1, %rdx
        movsd   (%rsi,%rdx,8), %xmm1
        subsd   %xmm1, %xmm0
.Lse\@:
        # neighbour k+1
        cmp     120(%rsp), %r10
        jge     .Lsf\@
        mov     %rax, %rdx
        add     $1, %rdx
        movsd   (%rsi,%rdx,8), %xmm1
        subsd   %xmm1, %xmm0
.Lsf\@:
        movsd   %xmm0, (%rdi,%rax,8)

        inc     %r10
        cmp     16(%rsp), %r10
        jl      .Lk\@
        inc     %r9
        cmp     8(%rsp), %r9
        jl      .Lj\@
        inc     %r8
        cmp     0(%rsp), %r8
        jl      .Li\@
        .endm

# ---------------------------------------------------------------
# DOT aoff, boff
#   xmm0 = sum over idx of a[idx]*b[idx], N = slot 72.
#   Clobbers rax, rcx, rsi, rdi, xmm0, xmm1.
# ---------------------------------------------------------------
        .macro DOT aoff, boff
        mov     \aoff(%rsp), %rsi
        mov     \boff(%rsp), %rdi
        mov     72(%rsp), %rcx
        xorpd   %xmm0, %xmm0
        xor     %eax, %eax
.Ld\@:
        movsd   (%rsi,%rax,8), %xmm1
        mulsd   (%rdi,%rax,8), %xmm1
        addsd   %xmm1, %xmm0
        inc     %rax
        cmp     %rcx, %rax
        jl      .Ld\@
        .endm

# ---------------------------------------------------------------
# cg
# ---------------------------------------------------------------
        .globl  cg
        .type   cg, @function
cg:
        push    %rbx
        sub     $128, %rsp

        # Frame slots
        mov     %rdi, 0(%rsp)               # nx
        mov     %rsi, 8(%rsp)               # ny
        mov     %rdx, 16(%rsp)              # nz
        mov     %rcx, 24(%rsp)              # iters
        mov     %r8, 32(%rsp)               # b
        mov     %r9, 40(%rsp)               # x
        mov     144(%rsp), %rax             # work (7th argument)
        mov     %rax, 48(%rsp)              # r = work

        mov     8(%rsp), %rax
        imulq   16(%rsp), %rax              # ny*nz
        mov     %rax, 80(%rsp)
        imulq   0(%rsp), %rax               # N = nx*ny*nz
        mov     %rax, 72(%rsp)

        mov     72(%rsp), %rcx              # N
        shl     $3, %rcx                    # N*8 bytes
        mov     48(%rsp), %rdx              # r
        lea     (%rdx,%rcx), %rax           # p = r + N
        mov     %rax, 56(%rsp)
        add     %rcx, %rax                  # q = p + N
        mov     %rax, 64(%rsp)

        mov     0(%rsp), %rax
        dec     %rax
        mov     %rax, 104(%rsp)             # nx-1
        mov     8(%rsp), %rax
        dec     %rax
        mov     %rax, 112(%rsp)             # ny-1
        mov     16(%rsp), %rax
        dec     %rax
        mov     %rax, 120(%rsp)             # nz-1

        # q = A(x)
        APPLY_A 40, 64

        # r = b - q ; p = r ; rr = r.r
        mov     32(%rsp), %rsi              # b
        mov     48(%rsp), %rdi              # r
        mov     56(%rsp), %r10              # p
        mov     64(%rsp), %r11              # q
        mov     72(%rsp), %rcx              # N
        xorpd   %xmm2, %xmm2                # rr accumulator
        xor     %eax, %eax
.Linit:
        movsd   (%rsi,%rax,8), %xmm0        # b
        subsd   (%r11,%rax,8), %xmm0        # b - A(x)
        movsd   %xmm0, (%rdi,%rax,8)        # r
        movsd   %xmm0, (%r10,%rax,8)        # p = r
        movapd  %xmm0, %xmm1
        mulsd   %xmm0, %xmm1
        addsd   %xmm1, %xmm2
        inc     %rax
        cmp     %rcx, %rax
        jl      .Linit
        movsd   %xmm2, 88(%rsp)             # rr

        # main iteration loop
        xor     %ebx, %ebx
.Lit:
        cmp     24(%rsp), %rbx
        jge     .Ldone

        # q = A(p)
        APPLY_A 56, 64

        # alpha = rr / (p.q)
        DOT     56, 64                      # xmm0 = p.q
        movsd   88(%rsp), %xmm1             # rr
        divsd   %xmm0, %xmm1                # alpha
        movsd   %xmm1, 96(%rsp)

        # x += alpha*p ; r -= alpha*q ; rrn = r.r
        mov     40(%rsp), %r8               # x
        mov     56(%rsp), %r9               # p
        mov     48(%rsp), %r10              # r
        mov     64(%rsp), %r11              # q
        mov     72(%rsp), %rcx              # N
        movsd   96(%rsp), %xmm3             # alpha
        xorpd   %xmm4, %xmm4                # rrn accumulator
        xor     %eax, %eax
.LA:
        movsd   (%r9,%rax,8), %xmm0         # p
        mulsd   %xmm3, %xmm0                # alpha*p
        addsd   (%r8,%rax,8), %xmm0         # x + alpha*p
        movsd   %xmm0, (%r8,%rax,8)

        movsd   (%r11,%rax,8), %xmm1        # q
        mulsd   %xmm3, %xmm1                # alpha*q
        movsd   (%r10,%rax,8), %xmm2        # r
        subsd   %xmm1, %xmm2                # r - alpha*q
        movsd   %xmm2, (%r10,%rax,8)
        mulsd   %xmm2, %xmm2
        addsd   %xmm2, %xmm4                # rrn += r^2

        inc     %rax
        cmp     %rcx, %rax
        jl      .LA

        # beta = rrn / rr ; rr = rrn
        movapd  %xmm4, %xmm5
        divsd   88(%rsp), %xmm5             # beta
        movsd   %xmm4, 88(%rsp)

        # p = r + beta*p
        mov     56(%rsp), %r9               # p
        mov     48(%rsp), %r10              # r
        mov     72(%rsp), %rcx              # N
        xor     %eax, %eax
.LB:
        movsd   (%r9,%rax,8), %xmm0         # p
        mulsd   %xmm5, %xmm0                # beta*p
        addsd   (%r10,%rax,8), %xmm0        # + r
        movsd   %xmm0, (%r9,%rax,8)
        inc     %rax
        cmp     %rcx, %rax
        jl      .LB

        inc     %rbx
        jmp     .Lit

.Ldone:
        movsd   88(%rsp), %xmm0             # return rr
        add     $128, %rsp
        pop     %rbx
        ret
        .size   cg, .-cg

        .section .rodata
        .align  8
cg_six:
        .double 6.0

        .section .note.GNU-stack,"",@progbits
