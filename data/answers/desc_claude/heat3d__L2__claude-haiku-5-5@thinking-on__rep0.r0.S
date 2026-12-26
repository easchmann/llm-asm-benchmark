# heat3d.S - explicit 3-D heat equation stencil, x86-64 SysV, GNU as (AT&T)
#
# void heat3d(long tsteps, long n, double *A, double *B);
#
# Each half-step sweeps src -> dst over the interior 1..n-2 in each dimension.
# Two half-steps make one time step (A->B, then B->A), so the loop runs
# 2*tsteps half-steps. Boundary elements are never written.
#
# Register map:
#   rdi  half-step counter
#   r12  src base pointer
#   r13  delta = dst - src (negated after each sweep to swap roles)
#   r15  m = n-2 (interior count)
#   rbx  s = 8*n     (byte stride in j)
#   rbp  p = 8*n*n   (byte stride in i)
#   rax  -s          (for j-1 addressing)
#   r11  -p          (for i-1 addressing)
#   r8   i counter, r9 plane pointer
#   rsi  j counter, r10 row pointer
#   rdx  current k pointer, rcx pair counter
#   xmm5 = 2*c, xmm6 = {0.125, 0.125}
#
# The k-direction is processed two points at a time with SSE2 (packed double).
# An odd remainder is handled by a scalar tail.

        .text
        .globl  heat3d
        .type   heat3d, @function

heat3d:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        test    %rdi, %rdi
        jle     .Ldone

        mov     %rsi, %r14              # n
        lea     -2(%rsi), %r15          # m = n - 2
        mov     %rsi, %rbx
        shl     $3, %rbx                # s = 8n
        mov     %rbx, %rbp
        imul    %rsi, %rbp              # p = 8n^2
        mov     %rbx, %rax
        neg     %rax                    # -s
        mov     %rbp, %r11
        neg     %r11                    # -p

        mov     %rdx, %r12              # src = A
        mov     %rcx, %r13
        sub     %rdx, %r13              # delta = B - A

        add     %rdi, %rdi              # half-steps = 2*tsteps

        movupd  .Lhalf(%rip), %xmm6     # 0.125 in both lanes

.Lhalf_step:
        mov     $1, %r8                 # i = 1
        lea     (%r12,%rbp), %r9        # plane = src + p   (i = 1)

.Li:
        lea     (%r9,%rbx), %r10        # row = plane + s   (j = 1)
        mov     $1, %rsi                # j = 1

.Lj:
        lea     8(%r10), %rdx           # cur = row + 8     (k = 1)
        mov     %r15, %rcx
        shr     $1, %rcx                # number of k-pairs
        jz      .Ltail

.Lpair:
        movupd  (%rdx), %xmm0           # c
        movapd  %xmm0, %xmm5
        addpd   %xmm5, %xmm5            # 2c

        movupd  (%rdx,%rbp), %xmm1      # i+1
        movupd  (%rdx,%r11), %xmm2      # i-1
        addpd   %xmm2, %xmm1
        subpd   %xmm5, %xmm1            # D_i

        movupd  (%rdx,%rbx), %xmm2      # j+1
        movupd  (%rdx,%rax), %xmm3      # j-1
        addpd   %xmm3, %xmm2
        subpd   %xmm5, %xmm2            # D_j
        addpd   %xmm2, %xmm1

        movupd  8(%rdx), %xmm2          # k+1
        movupd  -8(%rdx), %xmm3         # k-1
        addpd   %xmm3, %xmm2
        subpd   %xmm5, %xmm2            # D_k
        addpd   %xmm2, %xmm1            # D_i + D_j + D_k

        mulpd   %xmm6, %xmm1            # 0.125 * sum
        addpd   %xmm1, %xmm0            # c + 0.125 * sum
        movupd  %xmm0, (%rdx,%r13)      # dst

        add     $16, %rdx
        dec     %rcx
        jnz     .Lpair

.Ltail:
        test    $1, %r15
        jz      .Lnext_j

        movsd   (%rdx), %xmm0           # c
        movapd  %xmm0, %xmm5
        addsd   %xmm5, %xmm5            # 2c

        movsd   (%rdx,%rbp), %xmm1
        addsd   (%rdx,%r11), %xmm1
        subsd   %xmm5, %xmm1            # D_i

        movsd   (%rdx,%rbx), %xmm2
        addsd   (%rdx,%rax), %xmm2
        subsd   %xmm5, %xmm2            # D_j
        addsd   %xmm2, %xmm1

        movsd   8(%rdx), %xmm2
        addsd   -8(%rdx), %xmm2
        subsd   %xmm5, %xmm2            # D_k
        addsd   %xmm2, %xmm1

        mulsd   %xmm6, %xmm1
        addsd   %xmm1, %xmm0
        movsd   %xmm0, (%rdx,%r13)

.Lnext_j:
        add     %rbx, %r10              # row += s
        inc     %rsi
        cmp     %r15, %rsi
        jle     .Lj

        add     %rbp, %r9               # plane += p
        inc     %r8
        cmp     %r15, %r8
        jle     .Li

        # swap roles: new src = old dst, new delta = -delta
        add     %r13, %r12
        neg     %r13

        dec     %rdi
        jnz     .Lhalf_step

.Ldone:
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret

        .size   heat3d, .-heat3d

        .section .rodata
        .align  16
.Lhalf:
        .double 0.125, 0.125

        .section .note.GNU-stack, "", @progbits
