# double cg(long nx, long ny, long nz, long iters,
#           const double *b, double *x, double *work)
#
# Scalar SSE2 implementation that keeps the exact operation order
# of the reference C code.

        .text

# APPLY u, v   : v = A u   (7-point stencil with Dirichlet-like truncation)
# Uses: rax, rcx, rsi, rdi, r8, r9, r10, r11, xmm0, xmm1
# Stack locals: 0 nx, 8 ny, 16 nz, 24 nx-1, 32 ny-1, 40 nz-1
.macro APPLY ureg, vreg
        mov     \ureg, %rsi
        mov     \vreg, %rdi
        mov     8(%rsp), %r8
        imul    16(%rsp), %r8
        shl     $3, %r8                 # r8 = ny*nz*8
        mov     16(%rsp), %r9
        shl     $3, %r9                 # r9 = nz*8
        movsd   .LC6(%rip), %xmm1
        xor     %r10d, %r10d            # i
.Li\@:
        xor     %r11d, %r11d            # j
.Lj\@:
        xor     %ecx, %ecx              # k
.Lk\@:
        movsd   (%rsi), %xmm0
        mulsd   %xmm1, %xmm0
        test    %r10, %r10
        jz      .La\@
        mov     %rsi, %rax
        sub     %r8, %rax
        subsd   (%rax), %xmm0
.La\@:
        cmp     24(%rsp), %r10
        jge     .Lb\@
        subsd   (%rsi,%r8), %xmm0
.Lb\@:
        test    %r11, %r11
        jz      .Lc\@
        mov     %rsi, %rax
        sub     %r9, %rax
        subsd   (%rax), %xmm0
.Lc\@:
        cmp     32(%rsp), %r11
        jge     .Ld\@
        subsd   (%rsi,%r9), %xmm0
.Ld\@:
        test    %rcx, %rcx
        jz      .Le\@
        subsd   -8(%rsi), %xmm0
.Le\@:
        cmp     40(%rsp), %rcx
        jge     .Lf\@
        subsd   8(%rsi), %xmm0
.Lf\@:
        movsd   %xmm0, (%rdi)
        add     $8, %rsi
        add     $8, %rdi
        inc     %rcx
        cmp     16(%rsp), %rcx
        jl      .Lk\@
        inc     %r11
        cmp     8(%rsp), %r11
        jl      .Lj\@
        inc     %r10
        cmp     0(%rsp), %r10
        jl      .Li\@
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
        # work is at 64 + 48 + 8 = 120(%rsp)

        mov     %rdi, 0(%rsp)           # nx
        mov     %rsi, 8(%rsp)           # ny
        mov     %rdx, 16(%rsp)          # nz
        lea     -1(%rdi), %rax
        mov     %rax, 24(%rsp)          # nx-1
        lea     -1(%rsi), %rax
        mov     %rax, 32(%rsp)          # ny-1
        lea     -1(%rdx), %rax
        mov     %rax, 40(%rsp)          # nz-1
        mov     %rcx, 48(%rsp)          # iters

        mov     %r8, %rbp               # b
        mov     %r9, %r12               # x
        mov     120(%rsp), %r13         # r = work
        mov     %rdi, %rbx
        imul    %rsi, %rbx
        imul    %rdx, %rbx              # n
        mov     %rbx, 56(%rsp)
        lea     (%r13,%rbx,8), %r14     # p
        lea     (%r14,%rbx,8), %r15     # q

        APPLY   %r12, %r15              # q = A x

        # r = b - q ; p = r
        xor     %eax, %eax
.Linit:
        movsd   (%rbp,%rax,8), %xmm0
        subsd   (%r15,%rax,8), %xmm0
        movsd   %xmm0, (%r13,%rax,8)
        movsd   %xmm0, (%r14,%rax,8)
        inc     %rax
        cmp     %rbx, %rax
        jl      .Linit

        # rr = dot(r, r) -> xmm7
        pxor    %xmm7, %xmm7
        xor     %eax, %eax
.Ldot0:
        movsd   (%r13,%rax,8), %xmm1
        mulsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm7
        inc     %rax
        cmp     %rbx, %rax
        jl      .Ldot0

        xor     %ebp, %ebp              # it
        cmp     48(%rsp), %rbp
        jge     .Ldone

.Lit:
        APPLY   %r14, %r15              # q = A p

        # pq = dot(p, q) -> xmm0
        pxor    %xmm0, %xmm0
        xor     %eax, %eax
.Ldot1:
        movsd   (%r14,%rax,8), %xmm1
        mulsd   (%r15,%rax,8), %xmm1
        addsd   %xmm1, %xmm0
        inc     %rax
        cmp     %rbx, %rax
        jl      .Ldot1

        movapd  %xmm7, %xmm2
        divsd   %xmm0, %xmm2            # alpha

        # x += alpha p ; r -= alpha q
        xor     %eax, %eax
.Lupd:
        movsd   (%r14,%rax,8), %xmm0
        mulsd   %xmm2, %xmm0
        addsd   (%r12,%rax,8), %xmm0
        movsd   %xmm0, (%r12,%rax,8)
        movsd   (%r15,%rax,8), %xmm1
        mulsd   %xmm2, %xmm1
        movsd   (%r13,%rax,8), %xmm0
        subsd   %xmm1, %xmm0
        movsd   %xmm0, (%r13,%rax,8)
        inc     %rax
        cmp     %rbx, %rax
        jl      .Lupd

        # rr_new = dot(r, r) -> xmm3
        pxor    %xmm3, %xmm3
        xor     %eax, %eax
.Ldot2:
        movsd   (%r13,%rax,8), %xmm1
        mulsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm3
        inc     %rax
        cmp     %rbx, %rax
        jl      .Ldot2

        movapd  %xmm3, %xmm4
        divsd   %xmm7, %xmm4            # beta
        movapd  %xmm3, %xmm7            # rr = rr_new

        # p = r + beta p
        xor     %eax, %eax
.Lpupd:
        movsd   (%r14,%rax,8), %xmm0
        mulsd   %xmm4, %xmm0
        addsd   (%r13,%rax,8), %xmm0
        movsd   %xmm0, (%r14,%rax,8)
        inc     %rax
        cmp     %rbx, %rax
        jl      .Lpupd

        inc     %rbp
        cmp     48(%rsp), %rbp
        jl      .Lit

.Ldone:
        movapd  %xmm7, %xmm0
        add     $64, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret
        .size   cg, .-cg

        .section .rodata
        .align  8
.LC6:
        .double 6.0

        .section .note.GNU-stack,"",@progbits
