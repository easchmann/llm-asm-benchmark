# x86-64 GNU as (AT&T) implementation of conjugate gradient for the 7-point
# Dirichlet Laplacian on an nx x ny x nz grid.
#
# double cg(long nx, long ny, long nz, long iters,
#           const double *b, double *x, double *work)
#
# work is split into R = work, P = work + N, AP = work + 2N (N = nx*ny*nz).
# Only caller-saved registers (rax, rcx, rdx, rsi, rdi, r8-r11, xmm0-xmm6)
# are used, so no callee-saved registers need preserving. No calls are made.

        .text

# APPLY_A srcloc, dstloc
#   dst[idx] = (A src)[idx] for all grid points, where srcloc and dstloc are
#   memory operands holding base pointers. Clobbers rax, rdx, rsi, rdi, r8-r11,
#   xmm0. Uses the locals: nx=-48, ny=-56, nz=-64, nynz=-160 (%rbp).
        .macro APPLY_A srcloc, dstloc
        mov     \srcloc, %rsi
        mov     \dstloc, %rdi
        xor     %r8d, %r8d              # idx = 0
        xor     %r9d, %r9d              # i = 0
1:      xor     %r10d, %r10d            # j = 0
2:      xor     %r11d, %r11d            # k = 0
3:      movsd   (%rsi,%r8,8), %xmm0
        mulsd   six(%rip), %xmm0        # 6 * u[idx]

        # i-1 neighbour (idx - ny*nz), present if i > 0
        test    %r9, %r9
        jz      4f
        mov     %r8, %rdx
        sub     -160(%rbp), %rdx
        subsd   (%rsi,%rdx,8), %xmm0
4:      # i+1 neighbour (idx + ny*nz), present if i < nx-1
        lea     1(%r9), %rax
        cmp     -48(%rbp), %rax
        jae     5f
        mov     %r8, %rdx
        add     -160(%rbp), %rdx
        subsd   (%rsi,%rdx,8), %xmm0
5:      # j-1 neighbour (idx - nz), present if j > 0
        test    %r10, %r10
        jz      6f
        mov     %r8, %rdx
        sub     -64(%rbp), %rdx
        subsd   (%rsi,%rdx,8), %xmm0
6:      # j+1 neighbour (idx + nz), present if j < ny-1
        lea     1(%r10), %rax
        cmp     -56(%rbp), %rax
        jae     7f
        mov     %r8, %rdx
        add     -64(%rbp), %rdx
        subsd   (%rsi,%rdx,8), %xmm0
7:      # k-1 neighbour (idx - 1), present if k > 0
        test    %r11, %r11
        jz      8f
        lea     -1(%r8), %rdx
        subsd   (%rsi,%rdx,8), %xmm0
8:      # k+1 neighbour (idx + 1), present if k < nz-1
        lea     1(%r11), %rax
        cmp     -64(%rbp), %rax
        jae     9f
        lea     1(%r8), %rdx
        subsd   (%rsi,%rdx,8), %xmm0
9:      movsd   %xmm0, (%rdi,%r8,8)
        inc     %r8
        inc     %r11
        cmp     -64(%rbp), %r11
        jb      3b
        inc     %r10
        cmp     -56(%rbp), %r10
        jb      2b
        inc     %r9
        cmp     -48(%rbp), %r9
        jb      1b
        .endm

        .globl  cg
        .type   cg, @function
cg:
        push    %rbp
        mov     %rsp, %rbp
        sub     $176, %rsp

        # Locals (offsets from rbp):
        #  -48 nx, -56 ny, -64 nz, -72 N, -80 iters remaining, -88 b, -96 x,
        #  -104 R, -112 P, -120 AP, -128 rr, -136 alpha, -144 beta, -160 ny*nz
        mov     %rdi, -48(%rbp)
        mov     %rsi, -56(%rbp)
        mov     %rdx, -64(%rbp)
        mov     %rcx, -80(%rbp)
        mov     %r8,  -88(%rbp)
        mov     %r9,  -96(%rbp)
        mov     16(%rbp), %rax          # work (7th argument)
        mov     %rax, -104(%rbp)        # R = work

        # N = nx*ny*nz
        mov     %rdi, %rax
        imul    %rsi, %rax
        imul    %rdx, %rax
        mov     %rax, -72(%rbp)

        # P = R + N doubles, AP = P + N doubles
        shl     $3, %rax                # rax = 8N bytes
        mov     -104(%rbp), %rdx
        add     %rax, %rdx
        mov     %rdx, -112(%rbp)        # P
        add     %rax, %rdx
        mov     %rdx, -120(%rbp)        # AP

        # ny*nz
        mov     -56(%rbp), %rax
        imul    -64(%rbp), %rax
        mov     %rax, -160(%rbp)

        # AP = A x0
        APPLY_A -96(%rbp), -120(%rbp)

        # R = b - AP, P = R, rr = R^T R
        pxor    %xmm1, %xmm1
        xor     %eax, %eax
        mov     -88(%rbp), %rsi         # b
        mov     -104(%rbp), %rdi        # R
        mov     -112(%rbp), %rdx        # P
        mov     -120(%rbp), %rcx        # AP
.Lr0:
        movsd   (%rsi,%rax,8), %xmm0
        subsd   (%rcx,%rax,8), %xmm0
        movsd   %xmm0, (%rdi,%rax,8)
        movsd   %xmm0, (%rdx,%rax,8)
        mulsd   %xmm0, %xmm0
        addsd   %xmm0, %xmm1
        inc     %rax
        cmp     -72(%rbp), %rax
        jb      .Lr0
        movsd   %xmm1, -128(%rbp)       # rr

.Lmain:
        cmpq    $0, -80(%rbp)
        je      .Ldone

        # AP = A p
        APPLY_A -112(%rbp), -120(%rbp)

        # pAp = P^T AP
        pxor    %xmm2, %xmm2
        xor     %eax, %eax
        mov     -112(%rbp), %rsi        # P
        mov     -120(%rbp), %rcx        # AP
.Lpap:
        movsd   (%rsi,%rax,8), %xmm0
        mulsd   (%rcx,%rax,8), %xmm0
        addsd   %xmm0, %xmm2
        inc     %rax
        cmp     -72(%rbp), %rax
        jb      .Lpap

        # alpha = rr / pAp
        movsd   -128(%rbp), %xmm0
        divsd   %xmm2, %xmm0
        movsd   %xmm0, -136(%rbp)

        # x += alpha p ; r -= alpha AP ; rrnew = r^T r
        movsd   -136(%rbp), %xmm3       # alpha
        pxor    %xmm4, %xmm4
        xor     %eax, %eax
        mov     -96(%rbp), %rdi         # x
        mov     -112(%rbp), %rsi        # P
        mov     -104(%rbp), %rdx        # R
        mov     -120(%rbp), %rcx        # AP
.Lupd:
        movsd   (%rsi,%rax,8), %xmm0
        mulsd   %xmm3, %xmm0            # alpha * p
        addsd   (%rdi,%rax,8), %xmm0    # x + alpha * p
        movsd   %xmm0, (%rdi,%rax,8)

        movsd   (%rcx,%rax,8), %xmm1
        mulsd   %xmm3, %xmm1            # alpha * Ap
        movsd   (%rdx,%rax,8), %xmm0
        subsd   %xmm1, %xmm0            # r - alpha * Ap
        movsd   %xmm0, (%rdx,%rax,8)
        mulsd   %xmm0, %xmm0
        addsd   %xmm0, %xmm4            # rrnew += r^2
        inc     %rax
        cmp     -72(%rbp), %rax
        jb      .Lupd

        # beta = rrnew / rr ; rr = rrnew
        movsd   %xmm4, %xmm5
        divsd   -128(%rbp), %xmm5
        movsd   %xmm5, -144(%rbp)
        movsd   %xmm4, -128(%rbp)

        # p = r + beta * p
        movsd   -144(%rbp), %xmm3       # beta
        xor     %eax, %eax
        mov     -112(%rbp), %rsi        # P
        mov     -104(%rbp), %rdx        # R
.Lpupd:
        movsd   (%rsi,%rax,8), %xmm0
        mulsd   %xmm3, %xmm0
        addsd   (%rdx,%rax,8), %xmm0
        movsd   %xmm0, (%rsi,%rax,8)
        inc     %rax
        cmp     -72(%rbp), %rax
        jb      .Lpupd

        decq    -80(%rbp)
        jmp     .Lmain

.Ldone:
        movsd   -128(%rbp), %xmm0       # return r_iters^T r_iters
        mov     %rbp, %rsp
        pop     %rbp
        ret
        .size   cg, .-cg

        .section .rodata
        .align  8
six:
        .double 6.0

        .section .note.GNU-stack,"",@progbits
