# heat3d: 3D explicit heat-equation stencil, x86-64 SysV, GNU as (AT&T syntax).
# void heat3d(long tsteps, long n, double *A, double *B)
#
# Scalar SSE2 implementation. Each sweep reads from the source array and writes
# the interior of the destination array. The source and destination pointers are
# swapped after every sweep, and 2*tsteps sweeps are run in total.

        .section .rodata
        .align 8
.Lc125:
        .double 0.125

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

        # Arguments: rdi = tsteps, rsi = n, rdx = A (src), rcx = B (dst)
        movsd   .Lc125(%rip), %xmm14        # xmm14 = 0.125

        # Constants (independent of the sweep direction)
        mov     %rsi, %r8
        shl     $3, %r8                     # r8  = S = 8*n   (byte stride in j)
        mov     %r8, %r9
        imul    %rsi, %r9                   # r9  = P = 8*n*n (byte stride in i)
        mov     %r8, %r11
        neg     %r11                        # r11 = -S
        mov     %r9, %rax
        neg     %rax                        # rax = -P
        lea     -2(%rsi), %r13              # r13 = n-2 (interior count)

        mov     %rdi, %rsi
        shl     $1, %rsi                    # rsi = 2*tsteps sweep counter

.Lsweep:
        # Per-sweep setup
        mov     %rcx, %rbp
        sub     %rdx, %rbp                  # rbp = dst - src
        lea     (%rdx,%r9), %rdi            # rdi = src + P
        lea     8(%rdi,%r8), %rdi           # rdi = src + P + S + 8 = (1,1,1)
        mov     %r13, %r12                  # r12 = i count

.Li:
        mov     %rdi, %rbx                  # rbx = src (i,1,1)
        mov     %r13, %r15                  # r15 = j count

.Lj:
        lea     (%rbx,%rbp), %r14           # r14 = dst (i,j,1)
        mov     %r13, %r10                  # r10 = k count

.Lk:
        # c = A[i][j][k]
        movsd   (%rbx), %xmm0
        movapd  %xmm0, %xmm2
        addsd   %xmm2, %xmm2                # xmm2 = 2*c

        # i-direction: 0.125 * ((A[i+1] - 2c) + A[i-1])
        movsd   (%rbx,%r9), %xmm1
        subsd   %xmm2, %xmm1
        addsd   (%rbx,%rax), %xmm1
        mulsd   %xmm14, %xmm1
        addsd   %xmm1, %xmm0

        # j-direction
        movsd   (%rbx,%r8), %xmm1
        subsd   %xmm2, %xmm1
        addsd   (%rbx,%r11), %xmm1
        mulsd   %xmm14, %xmm1
        addsd   %xmm1, %xmm0

        # k-direction
        movsd   8(%rbx), %xmm1
        subsd   %xmm2, %xmm1
        addsd   -8(%rbx), %xmm1
        mulsd   %xmm14, %xmm1
        addsd   %xmm1, %xmm0

        movsd   %xmm0, (%r14)

        add     $8, %rbx
        add     $8, %r14
        dec     %r10
        jnz     .Lk

        add     $16, %rbx                   # (i,j,n-1) -> (i,j+1,1)
        dec     %r15
        jnz     .Lj

        add     %r9, %rdi                   # next i-row: (i+1,1,1)
        dec     %r12
        jnz     .Li

        # Swap source and destination for the next sweep
        xchg    %rdx, %rcx
        dec     %rsi
        jnz     .Lsweep

        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret

        .size   heat3d, .-heat3d

        .section .note.GNU-stack,"",@progbits
