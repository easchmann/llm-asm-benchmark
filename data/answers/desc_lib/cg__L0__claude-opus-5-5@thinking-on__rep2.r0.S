# double cg(long nx, long ny, long nz, long iters,
#           const double *b, double *x, double *work)
#
# Register usage (persistent):
#   rdi = nx, rsi = ny, rdx = nz
#   rbp = ny*nz*8 (plane stride in bytes)
#   r15 = nz*8    (row stride in bytes)
#   rbx = n
#   r12 = r, r13 = p, r14 = q
#   xmm6 = rr
# Stack: 0(%rsp)=b, 8(%rsp)=x, 16(%rsp)=remaining iterations

        .text

# apply U, V : v = A u   (clobbers rax, rcx, r8, r9, r10, r11, xmm0)
        .macro APPLY U, V
        mov     \U, %rcx                # pu
        mov     \V, %r8                 # pv
        xor     %eax, %eax              # i
1:
        xor     %r10d, %r10d            # j
2:
        xor     %r11d, %r11d            # k
3:
        movsd   (%rcx), %xmm0
        mulsd   .Lsix(%rip), %xmm0
        test    %rax, %rax
        jz      4f
        mov     %rcx, %r9
        sub     %rbp, %r9
        subsd   (%r9), %xmm0
4:
        lea     1(%rax), %r9
        cmp     %rdi, %r9
        jge     5f
        subsd   (%rcx,%rbp), %xmm0
5:
        test    %r10, %r10
        jz      6f
        mov     %rcx, %r9
        sub     %r15, %r9
        subsd   (%r9), %xmm0
6:
        lea     1(%r10), %r9
        cmp     %rsi, %r9
        jge     7f
        subsd   (%rcx,%r15), %xmm0
7:
        test    %r11, %r11
        jz      8f
        subsd   -8(%rcx), %xmm0
8:
        lea     1(%r11), %r9
        cmp     %rdx, %r9
        jge     9f
        subsd   8(%rcx), %xmm0
9:
        movsd   %xmm0, (%r8)
        add     $8, %rcx
        add     $8, %r8
        inc     %r11
        cmp     %rdx, %r11
        jl      3b
        inc     %r10
        cmp     %rsi, %r10
        jl      2b
        inc     %rax
        cmp     %rdi, %rax
        jl      1b
        .endm

# DOT A, B, OUT : OUT = sum A[i]*B[i]  (clobbers rax, xmm0)
        .macro DOT A, B, OUT
        xorpd   \OUT, \OUT
        xor     %eax, %eax
1:
        movsd   (\A,%rax,8), %xmm0
        mulsd   (\B,%rax,8), %xmm0
        addsd   %xmm0, \OUT
        inc     %rax
        cmp     %rbx, %rax
        jl      1b
        .endm

        .globl  cg
        .type   cg, @function
cg:
        push    %rbp
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $24, %rsp

        mov     %r8, 0(%rsp)            # b
        mov     %r9, 8(%rsp)            # x
        mov     %rcx, 16(%rsp)          # iters

        mov     80(%rsp), %r12          # work -> r
        mov     %rsi, %rbx
        imul    %rdx, %rbx              # plane = ny*nz
        lea     (,%rbx,8), %rbp         # plane bytes
        imul    %rdi, %rbx              # n
        lea     (%r12,%rbx,8), %r13     # p
        lea     (%r13,%rbx,8), %r14     # q
        lea     (,%rdx,8), %r15         # nz bytes

        # q = A x
        APPLY   8(%rsp), %r14

        # r = b - q ; p = r
        mov     0(%rsp), %r8
        xor     %eax, %eax
.Linit:
        movsd   (%r8,%rax,8), %xmm0
        subsd   (%r14,%rax,8), %xmm0
        movsd   %xmm0, (%r12,%rax,8)
        movsd   %xmm0, (%r13,%rax,8)
        inc     %rax
        cmp     %rbx, %rax
        jl      .Linit

        DOT     %r12, %r12, %xmm6       # rr

.Liter:
        cmpq    $0, 16(%rsp)
        jle     .Ldone

        APPLY   %r13, %r14              # q = A p

        DOT     %r13, %r14, %xmm1       # p.q
        movapd  %xmm6, %xmm2
        divsd   %xmm1, %xmm2            # alpha

        mov     8(%rsp), %r9            # x
        xor     %eax, %eax
.Lupd:
        movsd   (%r13,%rax,8), %xmm0
        mulsd   %xmm2, %xmm0
        addsd   (%r9,%rax,8), %xmm0
        movsd   %xmm0, (%r9,%rax,8)
        movsd   (%r14,%rax,8), %xmm0
        mulsd   %xmm2, %xmm0
        movsd   (%r12,%rax,8), %xmm3
        subsd   %xmm0, %xmm3
        movsd   %xmm3, (%r12,%rax,8)
        inc     %rax
        cmp     %rbx, %rax
        jl      .Lupd

        DOT     %r12, %r12, %xmm1       # rr_new
        movapd  %xmm1, %xmm2
        divsd   %xmm6, %xmm2            # beta
        movapd  %xmm1, %xmm6            # rr = rr_new

        xor     %eax, %eax
.Lpupd:
        movsd   (%r13,%rax,8), %xmm0
        mulsd   %xmm2, %xmm0
        addsd   (%r12,%rax,8), %xmm0
        movsd   %xmm0, (%r13,%rax,8)
        inc     %rax
        cmp     %rbx, %rax
        jl      .Lpupd

        decq    16(%rsp)
        jmp     .Liter

.Ldone:
        movapd  %xmm6, %xmm0
        add     $24, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        pop     %rbp
        ret
        .size   cg, .-cg

        .section .rodata
        .align  8
.Lsix:
        .double 6.0

        .section .note.GNU-stack,"",@progbits
