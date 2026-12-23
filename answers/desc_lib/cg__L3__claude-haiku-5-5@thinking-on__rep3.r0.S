# cg.S - Unpreconditioned conjugate gradient for the 3D 7-point Laplacian
# GNU as, AT&T syntax, x86-64 SysV ABI.
#
# double cg(long nx, long ny, long nz, long iters,
#           const double *b, double *x, double *work)
#
# work layout: r = work[0..N), p = work[N..2N), Ap = work[2N..3N), N = nx*ny*nz

        .text
        .globl  cg
        .type   cg, @function

cg:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $136, %rsp

        # Frame slots (relative to rsp):
        #   0 nx, 8 ny, 16 nz, 24 iteration counter, 32 b, 40 x,
        #   48 r, 56 p, 64 Ap, 72 N, 80 ny*nz, 88 matvec source,
        #   96 matvec mode (0 = initial residual, 1 = iteration),
        #   104 rr, 128 alpha
        mov     %rdi, 0(%rsp)
        mov     %rsi, 8(%rsp)
        mov     %rdx, 16(%rsp)
        mov     %rcx, 24(%rsp)
        mov     %r8, 32(%rsp)
        mov     %r9, 40(%rsp)
        mov     192(%rsp), %rax          # 7th argument: work
        mov     %rax, 48(%rsp)           # r = work

        mov     8(%rsp), %rax
        imul    16(%rsp), %rax           # ny*nz
        mov     %rax, 80(%rsp)
        imul    0(%rsp), %rax            # nx*ny*nz
        mov     %rax, 72(%rsp)           # N

        mov     72(%rsp), %rcx           # N
        mov     192(%rsp), %rdx          # work
        lea     (%rdx,%rcx,8), %rsi      # p = work + N
        mov     %rsi, 56(%rsp)
        lea     (%rsi,%rcx,8), %rdi      # Ap = p + N
        mov     %rdi, 64(%rsp)

        mov     $6, %eax
        cvtsi2sdq %rax, %xmm15           # xmm15 = 6.0

        # Initial matvec: Ap = A x
        movq    $0, 96(%rsp)
        mov     40(%rsp), %rax
        mov     %rax, 88(%rsp)
        jmp     matvec

# ---------------------------------------------------------------
# After Ap = A x: r = b - Ap, p = r, rr = r.r
# ---------------------------------------------------------------
init_after:
        mov     72(%rsp), %rcx           # N
        mov     32(%rsp), %rsi           # b
        mov     64(%rsp), %rdi           # Ap
        mov     48(%rsp), %rdx           # r
        mov     56(%rsp), %r8            # p
        xorpd   %xmm1, %xmm1             # rr
        xor     %eax, %eax
in_loop:
        cmp     %rcx, %rax
        jge     in_done
        movsd   (%rsi,%rax,8), %xmm0     # b[i]
        subsd   (%rdi,%rax,8), %xmm0     # b[i] - Ap[i]
        movsd   %xmm0, (%rdx,%rax,8)     # r[i]
        movsd   %xmm0, (%r8,%rax,8)      # p[i]
        mulsd   %xmm0, %xmm0
        addsd   %xmm0, %xmm1
        inc     %rax
        jmp     in_loop
in_done:
        movsd   %xmm1, 104(%rsp)         # rr
        # fall through to iter_loop

# ---------------------------------------------------------------
# Main iteration loop
# ---------------------------------------------------------------
iter_loop:
        cmpq    $0, 24(%rsp)
        je      done
        movq    $1, 96(%rsp)
        mov     56(%rsp), %rax           # source = p
        mov     %rax, 88(%rsp)
        jmp     matvec

# Ap = A p has been computed; finish the iteration.
iter_after:
        mov     72(%rsp), %rcx           # N
        mov     56(%rsp), %rsi           # p
        mov     64(%rsp), %rdi           # Ap
        mov     48(%rsp), %r8            # r
        mov     40(%rsp), %rdx           # x

        # pAp = p . Ap
        xorpd   %xmm1, %xmm1
        xor     %eax, %eax
ia_dot:
        cmp     %rcx, %rax
        jge     ia_dotdone
        movsd   (%rsi,%rax,8), %xmm0
        mulsd   (%rdi,%rax,8), %xmm0
        addsd   %xmm0, %xmm1
        inc     %rax
        jmp     ia_dot
ia_dotdone:
        # alpha = rr / pAp
        movsd   104(%rsp), %xmm2
        divsd   %xmm1, %xmm2
        movsd   %xmm2, 128(%rsp)

        # x += alpha p ; r -= alpha Ap ; rrnew = r.r
        xorpd   %xmm3, %xmm3
        xor     %eax, %eax
ia_upd:
        cmp     %rcx, %rax
        jge     ia_updone
        movsd   (%rsi,%rax,8), %xmm0     # p[i]
        mulsd   %xmm2, %xmm0             # alpha p[i]
        addsd   (%rdx,%rax,8), %xmm0     # + x[i]
        movsd   %xmm0, (%rdx,%rax,8)
        movsd   (%rdi,%rax,8), %xmm4     # Ap[i]
        mulsd   %xmm2, %xmm4             # alpha Ap[i]
        movsd   (%r8,%rax,8), %xmm5      # r[i]
        subsd   %xmm4, %xmm5
        movsd   %xmm5, (%r8,%rax,8)
        mulsd   %xmm5, %xmm5
        addsd   %xmm5, %xmm3
        inc     %rax
        jmp     ia_upd
ia_updone:
        # beta = rrnew / rr ; rr = rrnew
        movsd   104(%rsp), %xmm6         # old rr
        movapd  %xmm3, %xmm7
        divsd   %xmm6, %xmm7             # beta
        movsd   %xmm3, 104(%rsp)

        # p = r + beta p
        xor     %eax, %eax
ia_pup:
        cmp     %rcx, %rax
        jge     ia_pdone
        movsd   (%rsi,%rax,8), %xmm0
        mulsd   %xmm7, %xmm0
        addsd   (%r8,%rax,8), %xmm0
        movsd   %xmm0, (%rsi,%rax,8)
        inc     %rax
        jmp     ia_pup
ia_pdone:
        decq    24(%rsp)
        jmp     iter_loop

# ---------------------------------------------------------------
# Epilogue: return rr (= r.r of the final residual)
# ---------------------------------------------------------------
done:
        movsd   104(%rsp), %xmm0
        add     $136, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret

# ---------------------------------------------------------------
# Matrix-free operator: dst(Ap) = A * src
#   src = 88(%rsp), dst = 64(%rsp)
#   (A v)[i,j,k] = 6 v - sum of in-grid neighbours
# Flat index r11 runs linearly over all points.
# Registers: r8=i, r9=j, r10=k, r11=idx, r12=src, r13=dst,
#            r14=nx, r15=ny, rbp=nz, rbx=ny*nz
# ---------------------------------------------------------------
matvec:
        mov     88(%rsp), %r12
        mov     64(%rsp), %r13
        mov     0(%rsp), %r14
        mov     8(%rsp), %r15
        mov     16(%rsp), %rbp
        mov     80(%rsp), %rbx
        xor     %r8d, %r8d
        xor     %r11d, %r11d
mv_i:
        xor     %r9d, %r9d
mv_j:
        xor     %r10d, %r10d
mv_k:
        movsd   (%r12,%r11,8), %xmm0
        mulsd   %xmm15, %xmm0            # 6 v

        # i-1 neighbour
        test    %r8, %r8
        jz      mv_ni
        mov     %r11, %rax
        sub     %rbx, %rax
        subsd   (%r12,%rax,8), %xmm0
mv_ni:
        # i+1 neighbour (i < nx-1)
        lea     -1(%r14), %rax
        cmp     %rax, %r8
        jge     mv_pi
        mov     %r11, %rax
        add     %rbx, %rax
        subsd   (%r12,%rax,8), %xmm0
mv_pi:
        # j-1 neighbour
        test    %r9, %r9
        jz      mv_nj
        mov     %r11, %rax
        sub     %rbp, %rax
        subsd   (%r12,%rax,8), %xmm0
mv_nj:
        # j+1 neighbour (j < ny-1)
        lea     -1(%r15), %rax
        cmp     %rax, %r9
        jge     mv_pj
        mov     %r11, %rax
        add     %rbp, %rax
        subsd   (%r12,%rax,8), %xmm0
mv_pj:
        # k-1 neighbour
        test    %r10, %r10
        jz      mv_nk
        lea     -1(%r11), %rax
        subsd   (%r12,%rax,8), %xmm0
mv_nk:
        # k+1 neighbour (k < nz-1)
        lea     -1(%rbp), %rax
        cmp     %rax, %r10
        jge     mv_pk
        lea     1(%r11), %rax
        subsd   (%r12,%rax,8), %xmm0
mv_pk:
        movsd   %xmm0, (%r13,%r11,8)

        inc     %r11
        inc     %r10
        cmp     %rbp, %r10
        jl      mv_k
        inc     %r9
        cmp     %r15, %r9
        jl      mv_j
        inc     %r8
        cmp     %r14, %r8
        jl      mv_i

        # Return to the caller phase
        cmpq    $0, 96(%rsp)
        je      init_after
        jmp     iter_after

        .size   cg, .-cg
        .section .note.GNU-stack,"",@progbits
