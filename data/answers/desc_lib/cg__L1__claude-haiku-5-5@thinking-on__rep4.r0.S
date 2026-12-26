# cg: conjugate-gradient solve of the 6-point grid operator A(u) = 6u - (in-grid neighbours)
#
# double cg(long nx, long ny, long nz, long iters, const double *b, double *x, double *work)
#
# SysV register args: rdi=nx, rsi=ny, rdx=nz, rcx=iters, r8=b, r9=x, 7th arg (work) at 8(%rsp) on entry.
# work is split into r = work[0..N), p = work[N..2N), q = work[2N..3N).
#
# Stack frame (after 6 pushes and sub $64):
#   0(%rsp)  iterations remaining
#   8(%rsp)  b
#  16(%rsp)  x
#  24(%rsp)  r
#  32(%rsp)  p
#  40(%rsp)  q
#  48(%rsp)  rr
#  56(%rsp)  scratch (alpha, then rr_new)

        .section .rodata
        .align 8
six:    .double 6.0

        .text

# STENCIL: rbx = source array, rbp = destination array.
# Computes dst[c] = 6*src[c] - sum of in-grid neighbours of src[c].
# Clobbers rax, rdi, rsi, r8-r11. Preserves rbx, rbp, r12-r15.
.macro STENCIL
        mov     %r13, %rdi
        imul    %r14, %rdi              # rdi = ny*nz  (i-stride)
        mov     %r14, %rsi              # rsi = nz     (j-stride)
        xor     %r8d, %r8d              # i = 0
        xor     %r11d, %r11d            # c = 0
si_\@:
        xor     %r9d, %r9d              # j = 0
sj_\@:
        xor     %r10d, %r10d            # k = 0
sk_\@:
        movsd   (%rbx,%r11,8), %xmm0
        mulsd   six(%rip), %xmm0

        # i-1 neighbour
        test    %r8, %r8
        jz      sim_\@
        mov     %r11, %rax
        sub     %rdi, %rax
        subsd   (%rbx,%rax,8), %xmm0
sim_\@:
        # i+1 neighbour
        lea     1(%r8), %rax
        cmp     %r12, %rax
        je      sip_\@
        mov     %r11, %rax
        add     %rdi, %rax
        subsd   (%rbx,%rax,8), %xmm0
sip_\@:
        # j-1 neighbour
        test    %r9, %r9
        jz      sjm_\@
        mov     %r11, %rax
        sub     %rsi, %rax
        subsd   (%rbx,%rax,8), %xmm0
sjm_\@:
        # j+1 neighbour
        lea     1(%r9), %rax
        cmp     %r13, %rax
        je      sjp_\@
        mov     %r11, %rax
        add     %rsi, %rax
        subsd   (%rbx,%rax,8), %xmm0
sjp_\@:
        # k-1 neighbour
        test    %r10, %r10
        jz      skm_\@
        lea     -1(%r11), %rax
        subsd   (%rbx,%rax,8), %xmm0
skm_\@:
        # k+1 neighbour
        lea     1(%r10), %rax
        cmp     %r14, %rax
        je      skp_\@
        lea     1(%r11), %rax
        subsd   (%rbx,%rax,8), %xmm0
skp_\@:
        movsd   %xmm0, (%rbp,%r11,8)
        inc     %r11
        inc     %r10
        cmp     %r14, %r10
        jne     sk_\@
        inc     %r9
        cmp     %r13, %r9
        jne     sj_\@
        inc     %r8
        cmp     %r12, %r8
        jne     si_\@
.endm

# DOT: xmm0 = sum_{c<N} rbx[c]*rbp[c]. Clobbers rax, xmm0, xmm1.
.macro DOT
        xorpd   %xmm0, %xmm0
        xor     %eax, %eax
dot_\@:
        movsd   (%rbx,%rax,8), %xmm1
        mulsd   (%rbp,%rax,8), %xmm1
        addsd   %xmm1, %xmm0
        inc     %rax
        cmp     %r15, %rax
        jne     dot_\@
.endm

        .globl  cg
        .type   cg, @function
cg:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $64, %rsp

        mov     %rcx, 0(%rsp)           # iters
        mov     %r8, 8(%rsp)            # b
        mov     %r9, 16(%rsp)           # x

        mov     120(%rsp), %rax         # work (7th argument)
        mov     %rax, 24(%rsp)          # r = work

        mov     %rdi, %r12              # nx
        mov     %rsi, %r13              # ny
        mov     %rdx, %r14              # nz
        mov     %rdi, %r15              # N = nx*ny*nz
        imul    %rsi, %r15
        imul    %rdx, %r15

        lea     (%rax,%r15,8), %rcx     # p = work + N
        mov     %rcx, 32(%rsp)
        lea     (%rcx,%r15,8), %rcx     # q = work + 2N
        mov     %rcx, 40(%rsp)

        # r = A(x)
        mov     16(%rsp), %rbx
        mov     24(%rsp), %rbp
        STENCIL

        # r = b - r ; p = r
        mov     8(%rsp), %rsi
        mov     24(%rsp), %rdi
        mov     32(%rsp), %rdx
        xor     %eax, %eax
init_l:
        movsd   (%rsi,%rax,8), %xmm0
        subsd   (%rdi,%rax,8), %xmm0
        movsd   %xmm0, (%rdi,%rax,8)
        movsd   %xmm0, (%rdx,%rax,8)
        inc     %rax
        cmp     %r15, %rax
        jne     init_l

        # rr = r.r
        mov     24(%rsp), %rbx
        mov     24(%rsp), %rbp
        DOT
        movsd   %xmm0, 48(%rsp)

iter_loop:
        cmpq    $0, 0(%rsp)
        jle     done

        # q = A(p)
        mov     32(%rsp), %rbx
        mov     40(%rsp), %rbp
        STENCIL

        # pq = p.q ; alpha = rr / pq
        mov     32(%rsp), %rbx
        mov     40(%rsp), %rbp
        DOT
        movsd   48(%rsp), %xmm1
        divsd   %xmm0, %xmm1
        movsd   %xmm1, 56(%rsp)         # alpha

        # x = x + alpha*p
        movsd   56(%rsp), %xmm1
        mov     16(%rsp), %rdi
        mov     32(%rsp), %rdx
        xor     %eax, %eax
ax_l:
        movsd   (%rdx,%rax,8), %xmm0
        mulsd   %xmm1, %xmm0
        addsd   (%rdi,%rax,8), %xmm0
        movsd   %xmm0, (%rdi,%rax,8)
        inc     %rax
        cmp     %r15, %rax
        jne     ax_l

        # r = r - alpha*q
        movsd   56(%rsp), %xmm1
        mov     24(%rsp), %rdi
        mov     40(%rsp), %rdx
        xor     %eax, %eax
ru_l:
        movsd   (%rdx,%rax,8), %xmm0
        mulsd   %xmm1, %xmm0
        movsd   (%rdi,%rax,8), %xmm2
        subsd   %xmm0, %xmm2
        movsd   %xmm2, (%rdi,%rax,8)
        inc     %rax
        cmp     %r15, %rax
        jne     ru_l

        # rr_new = r.r
        mov     24(%rsp), %rbx
        mov     24(%rsp), %rbp
        DOT
        movsd   %xmm0, 56(%rsp)         # rr_new

        # beta = rr_new / rr
        movsd   56(%rsp), %xmm1
        divsd   48(%rsp), %xmm1

        # p = r + beta*p
        mov     24(%rsp), %rsi
        mov     32(%rsp), %rdx
        xor     %eax, %eax
pu_l:
        movsd   (%rdx,%rax,8), %xmm0
        mulsd   %xmm1, %xmm0
        addsd   (%rsi,%rax,8), %xmm0
        movsd   %xmm0, (%rdx,%rax,8)
        inc     %rax
        cmp     %r15, %rax
        jne     pu_l

        # rr = rr_new
        movsd   56(%rsp), %xmm0
        movsd   %xmm0, 48(%rsp)

        decq    0(%rsp)
        jmp     iter_loop

done:
        movsd   48(%rsp), %xmm0
        add     $64, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret
        .size   cg, .-cg

        .section .note.GNU-stack,"",@progbits
