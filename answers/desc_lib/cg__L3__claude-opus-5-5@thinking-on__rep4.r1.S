# double cg(long nx, long ny, long nz, long iters,
#           const double *b, double *x, double *work)
#
# work layout: r = work[0..N), p = work[N..2N), q = work[2N..3N)

        .text

# MATVEC S, D : D = A * S   (7-point Laplacian, zero boundaries)
# Uses: rdi=nx, rsi=ny, rdx=nz, rbp=ny*nz*8, xmm7=6.0
# Clobbers: rax, r10, r11, rcx, r8, r9, xmm0
.macro MATVEC S, D
        mov     \S, %rax
        mov     \D, %r10
        xor     %r11, %r11              # i
.Li\@:
        xor     %rcx, %rcx              # j
.Lj\@:
        xor     %r8, %r8                # k
.Lk\@:
        movsd   (%rax), %xmm0
        mulsd   %xmm7, %xmm0
        test    %r8, %r8
        jz      1f
        subsd   -8(%rax), %xmm0
1:
        lea     1(%r8), %r9
        cmp     %rdx, %r9
        jae     2f
        subsd   8(%rax), %xmm0
2:
        test    %rcx, %rcx
        jz      3f
        mov     %rdx, %r9
        neg     %r9
        subsd   (%rax,%r9,8), %xmm0
3:
        lea     1(%rcx), %r9
        cmp     %rsi, %r9
        jae     4f
        subsd   (%rax,%rdx,8), %xmm0
4:
        test    %r11, %r11
        jz      5f
        mov     %rax, %r9
        sub     %rbp, %r9
        subsd   (%r9), %xmm0
5:
        lea     1(%r11), %r9
        cmp     %rdi, %r9
        jae     6f
        subsd   (%rax,%rbp), %xmm0
6:
        movsd   %xmm0, (%r10)
        add     $8, %rax
        add     $8, %r10
        inc     %r8
        cmp     %rdx, %r8
        jb      .Lk\@
        inc     %rcx
        cmp     %rsi, %rcx
        jb      .Lj\@
        inc     %r11
        cmp     %rdi, %r11
        jb      .Li\@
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
        sub     $24, %rsp

        mov     %r8, 0(%rsp)            # b
        mov     %r9, 8(%rsp)            # x
        mov     %rcx, %rbx              # iters

        mov     %rsi, %rax
        imul    %rdx, %rax              # plane = ny*nz
        mov     %rax, %rbp
        shl     $3, %rbp                # plane*8
        mov     %rax, %r12
        imul    %rdi, %r12              # N

        mov     80(%rsp), %r13          # work (7th arg: 24 + 48 + 8)
        lea     (%r13,%r12,8), %r14     # p
        lea     (%r14,%r12,8), %r15     # q

        mov     $0x4018000000000000, %rax   # 6.0
        movq    %rax, %xmm7

        # q = A x
        MATVEC  8(%rsp), %r15

        # r = b - q ; p = r ; rr = r.r
        mov     0(%rsp), %rax
        xor     %rcx, %rcx
        pxor    %xmm6, %xmm6
.Linit:
        movsd   (%rax,%rcx,8), %xmm0
        subsd   (%r15,%rcx,8), %xmm0
        movsd   %xmm0, (%r13,%rcx,8)
        movsd   %xmm0, (%r14,%rcx,8)
        mulsd   %xmm0, %xmm0
        addsd   %xmm0, %xmm6
        inc     %rcx
        cmp     %r12, %rcx
        jb      .Linit

        test    %rbx, %rbx
        jz      .Ldone

.Liter:
        # q = A p
        MATVEC  %r14, %r15

        # pAp = p.q
        xor     %rcx, %rcx
        pxor    %xmm1, %xmm1
.Ldot:
        movsd   (%r14,%rcx,8), %xmm0
        mulsd   (%r15,%rcx,8), %xmm0
        addsd   %xmm0, %xmm1
        inc     %rcx
        cmp     %r12, %rcx
        jb      .Ldot

        movapd  %xmm6, %xmm2
        divsd   %xmm1, %xmm2            # alpha

        # x += alpha p ; r -= alpha q ; rrnew = r.r
        mov     8(%rsp), %rax
        xor     %rcx, %rcx
        pxor    %xmm3, %xmm3
.Lupd:
        movsd   (%r14,%rcx,8), %xmm0
        mulsd   %xmm2, %xmm0
        addsd   (%rax,%rcx,8), %xmm0
        movsd   %xmm0, (%rax,%rcx,8)
        movsd   (%r15,%rcx,8), %xmm1
        mulsd   %xmm2, %xmm1
        movsd   (%r13,%rcx,8), %xmm0
        subsd   %xmm1, %xmm0
        movsd   %xmm0, (%r13,%rcx,8)
        mulsd   %xmm0, %xmm0
        addsd   %xmm0, %xmm3
        inc     %rcx
        cmp     %r12, %rcx
        jb      .Lupd

        movapd  %xmm3, %xmm4
        divsd   %xmm6, %xmm4            # beta
        movapd  %xmm3, %xmm6            # rr = rrnew

        # p = r + beta p
        xor     %rcx, %rcx
.Lpup:
        movsd   (%r14,%rcx,8), %xmm0
        mulsd   %xmm4, %xmm0
        addsd   (%r13,%rcx,8), %xmm0
        movsd   %xmm0, (%r14,%rcx,8)
        inc     %rcx
        cmp     %r12, %rcx
        jb      .Lpup

        dec     %rbx
        jnz     .Liter

.Ldone:
        movapd  %xmm6, %xmm0
        add     $24, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret
        .size   cg, .-cg

        .section .note.GNU-stack,"",@progbits
