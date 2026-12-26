# jacobi2d(tsteps, n, A, B)
#
# x86-64 Linux, System V ABI, GNU assembler (AT&T syntax).
#
# For each of tsteps iterations:
#   sweep 1 :  B[i][j] = 0.2*(A[i][j]+A[i][j-1]+A[i][j+1]+A[i+1][j]+A[i-1][j])
#   sweep 2 :  A[i][j] = 0.2*(B[i][j]+B[i][j-1]+B[i][j+1]+B[i+1][j]+B[i-1][j])
# for 1 <= i,j <= n-2 ; the borders of A and B are never touched.
#
# Both sweeps run the identical kernel, only the source/destination arrays are
# swapped (registers %r13 / %r14), so the code exists only once.
#
# Per row the kernel stores 4 doubles per iteration using unaligned VEX loads
# (base pointer points at column j-1 of the row):
#     center = [+8]  (A[i][j  .. j+3])
#     left   = [0]   (A[i][j-1.. j+2])
#     right  = [+16] (A[i][j+1.. j+4])
#     down   = [+8]  of the row below,  up = [+8] of the row above.
# A short tail (0..3 columns) is finished with one 2-wide and/or one scalar step.
# All memory accesses stay inside the arrays for n >= 3.

        .text
        .p2align 4
        .globl  jacobi2d
        .type   jacobi2d, @function
jacobi2d:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        testq   %rdi, %rdi
        jle     .Lexit                       # tsteps <= 0 -> nothing to do

        movq    %rdi, %r15                   # r15 = tsteps
        movq    %rsi, %rbp                   # rbp = n
        leaq    (,%rsi,8), %r12              # r12 = rowbytes = 8*n
        movq    %rdx, %r13                   # r13 = src (A at the beginning)
        movq    %rcx, %r14                   # r14 = dst (B at the beginning)

        # w = n-2 interior columns:  k = w/4 full vector chunks, r = w%4 tail
        leaq    -2(%rsi), %rax
        movq    %rax, %rsi
        shrq    $2, %rsi                     # rsi = k  (chunks per row)
        andl    $3, %eax                     # eax = r  (tail elements per row)

        vbroadcastsd .LC0(%rip), %ymm9       # ymm9 = 0.2 in all four lanes

        .p2align 4
.Ltsteps:
        movl    $2, %ebx                     # two sweeps per time step

.Lsweeps:
        # Row pointers for the first interior row i = 1:
        #   %r8  = &src[i-1][0], %r9 = &src[i][0], %r10 = &src[i+1][0]
        #   %r11 = &dst[i][1]
        movq    %r13, %r8
        leaq    (%r13,%r12), %r9
        leaq    (%r13,%r12,2), %r10
        leaq    8(%r14,%r12), %r11
        leaq    -2(%rbp), %rdi               # rdi = n-2 rows
        testq   %rdi, %rdi
        jle     .Lsweep_done

        .p2align 4
.Lrow:
        movq    %rsi, %rcx                   # rcx = chunk count for this row
        testq   %rcx, %rcx
        jz      .Lvec_done

        .p2align 4
.Lvec:
        # dst[i][j..j+3] = 0.2*( src[i][j..j+3] + src[i][j-1..j+2]
        #                      + src[i][j+1..j+4] + src[i+1][j..j+3]
        #                      + src[i-1][j..j+3] )
        vmovupd 8(%r9), %ymm5                # center
        vaddpd  (%r9), %ymm5, %ymm5          # + left
        vaddpd  16(%r9), %ymm5, %ymm5        # + right
        vaddpd  8(%r10), %ymm5, %ymm5        # + below
        vaddpd  8(%r8), %ymm5, %ymm5         # + above
        vmulpd  %ymm9, %ymm5, %ymm5          # * 0.2
        vmovupd %ymm5, (%r11)                # store interior columns
        addq    $32, %r8
        addq    $32, %r9
        addq    $32, %r10
        addq    $32, %r11
        decq    %rcx
        jnz     .Lvec

.Lvec_done:
        movq    %rax, %rdx                   # tail length (0..3)
        testq   %rdx, %rdx
        jz      .Lrow_done
        cmpq    $2, %rdx
        jl      .Ltail1

        # two leftover columns -> one 128-bit step
        vmovupd 8(%r9), %xmm5
        vaddpd  (%r9), %xmm5, %xmm5
        vaddpd  16(%r9), %xmm5, %xmm5
        vaddpd  8(%r10), %xmm5, %xmm5
        vaddpd  8(%r8), %xmm5, %xmm5
        vmulpd  %xmm9, %xmm5, %xmm5
        vmovupd %xmm5, (%r11)
        addq    $16, %r8
        addq    $16, %r9
        addq    $16, %r10
        addq    $16, %r11
        subq    $2, %rdx
        jz      .Lrow_done

.Ltail1:
        # single leftover column -> one scalar step
        vmovsd  8(%r9), %xmm5
        vaddsd  (%r9), %xmm5, %xmm5
        vaddsd  16(%r9), %xmm5, %xmm5
        vaddsd  8(%r10), %xmm5, %xmm5
        vaddsd  8(%r8), %xmm5, %xmm5
        vmulsd  %xmm9, %xmm5, %xmm5
        vmovsd  %xmm5, (%r11)
        addq    $8, %r8
        addq    $8, %r9
        addq    $8, %r10
        addq    $8, %r11

.Lrow_done:
        # pointers have advanced 8*(n-2) bytes; 16 more bytes jump to the
        # start of the next row (and to &dst[i+1][1]).
        addq    $16, %r8
        addq    $16, %r9
        addq    $16, %r10
        addq    $16, %r11
        decq    %rdi
        jnz     .Lrow

.Lsweep_done:
        xchgq   %r13, %r14                   # swap source and destination
        decl    %ebx
        jnz     .Lsweeps

        decq    %r15
        jnz     .Ltsteps

.Lexit:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret


        .section .rodata
        .align 8
.LC0:
        .double 0.2

        .section .note.GNU-stack,"",@progbits
