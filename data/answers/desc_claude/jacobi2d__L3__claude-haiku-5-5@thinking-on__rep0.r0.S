/* void jacobi2d(long tsteps, long n, double *A, double *B)
 *
 * Each time step does two sweeps (A->B, then B->A). Sums are accumulated in
 * the same order in the AVX (4-wide) and scalar tail paths, so both produce
 * bit-identical results. Border elements are never written.
 *
 * Register use (callee-saved registers are pushed and restored):
 *   r12  source matrix base        r13  destination matrix base (swapped per sweep)
 *   r8   sweeps remaining (2*tsteps)
 *   r10  row stride in bytes (n*8)
 *   r11  n-5 (last j at which a 4-wide vector fits)
 *   r15  n-2 (last interior index)
 *   r14  i (row counter)
 *   rbx  row i-1 of source         rax  row i of source
 *   rbp  row i+1 of source         rdx  row i of destination
 *   rcx  j (column counter)
 *   ymm15 / xmm15  broadcast 0.2
 */

        .section .rodata
        .align  8
.LC0:
        .double 0.2

        .text
        .globl  jacobi2d
        .type   jacobi2d, @function

jacobi2d:
        test    %rdi, %rdi              # tsteps <= 0: nothing to do
        jle     .Lret

        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        mov     %rsi, %r10
        shl     $3, %r10                # r10 = row stride in bytes
        lea     -2(%rsi), %r15          # r15 = n-2
        lea     -5(%rsi), %r11          # r11 = n-5
        mov     %rdx, %r12              # src = A
        mov     %rcx, %r13              # dst = B
        lea     (%rdi,%rdi), %r8        # 2*tsteps sweeps
        vbroadcastsd .LC0(%rip), %ymm15

.Lsweep:
        # Row pointers for the first interior row (i = 1)
        mov     %r12, %rbx              # row 0 of src
        lea     (%r12,%r10), %rax       # row 1 of src
        lea     (%rax,%r10), %rbp       # row 2 of src
        lea     (%r13,%r10), %rdx       # row 1 of dst
        mov     $1, %r14                # i = 1

.Li:
        mov     $1, %rcx                # j = 1

        # ---- 4-wide AVX loop: while j <= n-5 (so j..j+3 <= n-2) ----
.Lvec:
        cmp     %r11, %rcx
        jg      .Lvec_done
        vmovupd (%rax,%rcx,8), %ymm0                 # c  = A[i][j]
        vaddpd  -8(%rax,%rcx,8), %ymm0, %ymm0        # + A[i][j-1]
        vaddpd  8(%rax,%rcx,8), %ymm0, %ymm0         # + A[i][j+1]
        vaddpd  (%rbx,%rcx,8), %ymm0, %ymm0          # + A[i-1][j]
        vaddpd  (%rbp,%rcx,8), %ymm0, %ymm0          # + A[i+1][j]
        vmulpd  %ymm15, %ymm0, %ymm0                 # * 0.2
        vmovupd %ymm0, (%rdx,%rcx,8)
        add     $4, %rcx
        jmp     .Lvec
.Lvec_done:

        # ---- scalar tail: j <= n-2 ----
.Lsc:
        cmp     %r15, %rcx
        jg      .Lrow_done
        vmovsd  (%rax,%rcx,8), %xmm0
        vaddsd  -8(%rax,%rcx,8), %xmm0, %xmm0
        vaddsd  8(%rax,%rcx,8), %xmm0, %xmm0
        vaddsd  (%rbx,%rcx,8), %xmm0, %xmm0
        vaddsd  (%rbp,%rcx,8), %xmm0, %xmm0
        vmulsd  %xmm15, %xmm0, %xmm0
        vmovsd  %xmm0, (%rdx,%rcx,8)
        inc     %rcx
        jmp     .Lsc
.Lrow_done:

        # Advance to the next row
        mov     %rax, %rbx              # row i-1 <- row i
        mov     %rbp, %rax              # row i   <- row i+1
        add     %r10, %rbp              # row i+1 <- row i+2
        add     %r10, %rdx              # dst row advances
        inc     %r14
        cmp     %r15, %r14
        jle     .Li

        # Swap source and destination for the next sweep
        xchg    %r12, %r13
        dec     %r8
        jnz     .Lsweep

        vzeroupper
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
.Lret:
        ret
        .size   jacobi2d, .-jacobi2d

        .section .note.GNU-stack,"",@progbits
