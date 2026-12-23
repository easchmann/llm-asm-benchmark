# heat3d: 3D heat stencil, x86-64 System V, GNU as (AT&T syntax)
#
# void heat3d(long tsteps, long n, double *A, double *B)
#
# Each time step is two sweeps: A -> B, then B -> A. The two sweeps are
# run as one loop of 2*tsteps passes, swapping the source and destination
# pointers after each pass. Scalar SSE2 is used, and the floating-point
# operations are performed in the same order as the reference C expression.

        .section .rodata
        .align  8
.Lc_0125:
        .double 0.125
.Lc_2:
        .double 2.0

        .text
        .globl  heat3d
        .type   heat3d, @function

# Register map:
#   rbx = n
#   rbp = 8*n                (byte stride along j)
#   r12 = 8*n*n              (byte stride along i)
#   r13 = source base        (swapped every pass)
#   r14 = destination base   (swapped every pass)
#   r15 = passes remaining   (2*tsteps)
#   r10 = n-2                (inner k count)
#   r11 = n-1                (loop bound for i and j)
#   r8  = i,  r9 = j,  rcx = k counter
#   rsi = source pointer at (i,j,k), rdi = destination pointer at (i,j,k)
#   xmm6 = 0.125, xmm7 = 2.0

heat3d:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        test    %rdi, %rdi
        jle     .Ldone

        mov     %rsi, %rbx              # n
        mov     %rdx, %r13              # src = A
        mov     %rcx, %r14              # dst = B
        mov     %rdi, %r15
        shl     $1, %r15                # passes = 2*tsteps

        lea     (,%rbx,8), %rbp         # 8*n
        mov     %rbx, %r12
        imul    %rbx, %r12
        shl     $3, %r12                # 8*n*n

        lea     -2(%rbx), %r10          # n-2
        lea     -1(%rbx), %r11          # n-1

        movsd   .Lc_0125(%rip), %xmm6
        movsd   .Lc_2(%rip), %xmm7

.Lpass:
        mov     $1, %r8                 # i = 1
.Li:
        mov     $1, %r9                 # j = 1
.Lj:
        # rax = ((i*n + j)*n + 1)
        mov     %r8, %rax
        imul    %rbx, %rax
        add     %r9, %rax
        imul    %rbx, %rax
        add     $1, %rax

        lea     (%r13,%rax,8), %rsi     # src at (i,j,1)
        lea     (%r14,%rax,8), %rdi     # dst at (i,j,1)
        mov     %r10, %rcx              # k count = n-2

.Lk:
        movsd   (%rsi), %xmm1           # c = A(i,j,k)
        movapd  %xmm1, %xmm4
        mulsd   %xmm7, %xmm4            # 2c

        # X term: 0.125*((xp - 2c) + xm)
        movsd   (%rsi,%r12), %xmm2      # xp
        subsd   %xmm4, %xmm2
        mov     %rsi, %rax
        sub     %r12, %rax
        addsd   (%rax), %xmm2           # + xm
        mulsd   %xmm6, %xmm2

        # Y term: 0.125*((yp - 2c) + ym)
        movsd   (%rsi,%rbp), %xmm3      # yp
        subsd   %xmm4, %xmm3
        mov     %rsi, %rax
        sub     %rbp, %rax
        addsd   (%rax), %xmm3           # + ym
        mulsd   %xmm6, %xmm3
        addsd   %xmm3, %xmm2            # tX + tY

        # Z term: 0.125*((zp - 2c) + zm)
        movsd   8(%rsi), %xmm3          # zp
        subsd   %xmm4, %xmm3
        addsd   -8(%rsi), %xmm3         # + zm
        mulsd   %xmm6, %xmm3
        addsd   %xmm3, %xmm2            # + tZ

        addsd   %xmm1, %xmm2            # + c

        movsd   %xmm2, (%rdi)

        add     $8, %rsi
        add     $8, %rdi
        dec     %rcx
        jnz     .Lk

        inc     %r9
        cmp     %r11, %r9
        jl      .Lj

        inc     %r8
        cmp     %r11, %r8
        jl      .Li

        # swap source and destination for the next sweep
        xchg    %r13, %r14
        dec     %r15
        jnz     .Lpass

.Ldone:
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret
        .size   heat3d, .-heat3d

        .section .note.GNU-stack,"",@progbits
