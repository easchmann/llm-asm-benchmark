        .text
        .globl  jacobi1d
        .type   jacobi1d, @function

/*
 * void jacobi1d(long tsteps, long n, double *A, double *B);
 *
 * SysV ABI:  rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * Repeats tsteps times:
 *   for i = 1 .. n-2:  B[i] = (A[i-1] + A[i] + A[i+1]) / 3
 *   for i = 1 .. n-2:  A[i] = (B[i-1] + B[i] + B[i+1]) / 3
 *
 * Elements 0 and n-1 of both arrays are never written.
 *
 * The inner loops are vectorised over j = 0 .. n-3, where
 *   out[j+1] = (in[j] + in[j+1] + in[j+2]) / 3
 * so the three source vectors start at in[0], in[1], in[2] and the
 * destination starts at out[1]; all accesses stay inside the arrays.
 * 4 doubles per YMM vector; the (n-2) % 4 leftover elements are done
 * with scalar SSE code.  Only caller saved GPRs are used, no stack.
 */

        .p2align 4
jacobi1d:
        lea     -2(%rsi), %r8                  /* r8 = n-2 = #elements to update */
        vbroadcastsd .Lthree(%rip), %ymm15     /* ymm15 = [3.0 3.0 3.0 3.0]      */

        .p2align 4
.Ltstep:
        /* ---------- pass 1:  B[i] <- (A[i-1]+A[i]+A[i+1])/3 ---------- */
        mov     %r8, %rax
        shr     $2, %rax                       /* # of 4-wide vectors  */
        xor     %r9, %r9                       /* byte offset into arrays */
        test    %rax, %rax
        je      .Lp1_tail

        .p2align 4
.Lp1_vec:
        vmovupd  (%rdx,%r9),   %ymm0           /* A[j..j+3]   = A[i-1] */
        vmovupd  8(%rdx,%r9),  %ymm1           /* A[j+1..j+4] = A[i]   */
        vmovupd  16(%rdx,%r9), %ymm2           /* A[j+2..j+5] = A[i+1] */
        vaddpd   %ymm1, %ymm0, %ymm0           /* (A[i-1]+A[i])        */
        vaddpd   %ymm2, %ymm0, %ymm0           /* + A[i+1]             */
        vdivpd   %ymm15, %ymm0, %ymm0          /* / 3                  */
        vmovupd  %ymm0, 8(%rcx,%r9)            /* B[j+1..j+4]          */
        add      $32, %r9
        dec      %rax
        jnz      .Lp1_vec

.Lp1_tail:
        mov      %r8, %r10
        and      $3, %r10                      /* remaining elements   */
        je       .Lp2
        .p2align 4
.Lp1_sca:
        vmovsd   (%rdx,%r9),   %xmm0
        vaddsd   8(%rdx,%r9),  %xmm0, %xmm0
        vaddsd   16(%rdx,%r9), %xmm0, %xmm0
        vdivsd   %xmm15, %xmm0, %xmm0
        vmovsd   %xmm0, 8(%rcx,%r9)
        add      $8, %r9
        dec      %r10
        jnz      .Lp1_sca

        /* ---------- pass 2:  A[i] <- (B[i-1]+B[i]+B[i+1])/3 ---------- */
        .p2align 4
.Lp2:
        mov     %r8, %rax
        shr     $2, %rax
        xor     %r9, %r9
        test    %rax, %rax
        je      .Lp2_tail

        .p2align 4
.Lp2_vec:
        vmovupd  (%rcx,%r9),   %ymm0
        vmovupd  8(%rcx,%r9),  %ymm1
        vmovupd  16(%rcx,%r9), %ymm2
        vaddpd   %ymm1, %ymm0, %ymm0
        vaddpd   %ymm2, %ymm0, %ymm0
        vdivpd   %ymm15, %ymm0, %ymm0
        vmovupd  %ymm0, 8(%rdx,%r9)            /* A[j+1..j+4] */
        add      $32, %r9
        dec      %rax
        jnz      .Lp2_vec

.Lp2_tail:
        mov      %r8, %r10
        and      $3, %r10
        je       .Ltstep_next
        .p2align 4
.Lp2_sca:
        vmovsd   (%rcx,%r9),   %xmm0
        vaddsd   8(%rcx,%r9),  %xmm0, %xmm0
        vaddsd   16(%rcx,%r9), %xmm0, %xmm0
        vdivsd   %xmm15, %xmm0, %xmm0
        vmovsd   %xmm0, 8(%rdx,%r9)
        add      $8, %r9
        dec      %r10
        jnz      .Lp2_sca

.Ltstep_next:
        dec      %rdi
        jnz      .Ltstep

        vzeroupper
        ret

        .size   jacobi1d, .-jacobi1d

        .section .rodata
        .p2align 3
.Lthree:
        .double 3.0

        .section .note.GNU-stack,"",@progbits
