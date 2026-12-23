/* ==========================================================================
   trmm : BLAS-like operation  B ← α·( B + A·B )
   A is m×m unit-lower-triangular, B is m×n, all row-major, double.
   ------------------------------------------------------------
   Pseudocode:
       for i = 0 .. m-1
           for j = 0 .. n-1
               sum = B[i,j]
               for k = i+1 .. m-1
                   sum += A[k,i] * B[k,j]
               B[i,j] = α * sum
   ------------------------------------------------------------
   Vectorised inner loop with AVX2 (4 doubles per iteration).
   Non-vector remainder handled with scalar code.
   ========================================================================== */
   .text
   .globl  trmm
   .type   trmm,@function
   .align  32
trmm:
   /* ----------------------------------------------------------------
      Register mapping (System V AMD64 ABI)
      RDI  = m                (int64)
      RSI  = n                (int64)
      XMM0 = alpha            (double)
      RDX  = A (const double*)
      RCX  = B (double*)
      ---------------------------------------------------------------- */
   push    %rbp
   push    %rbx
   push    %r12
   push    %r13
   push    %r14
   push    %r15

   mov     %rdi, %rbp        /* m */
   mov     %rsi, %r14        /* n */
   mov     %rdx, %r15        /* A base */
   mov     %rcx, %r13        /* B base */

   /* broadcast α to YMM0 */
   vmovsd  %xmm0, %xmm1
   vbroadcastsd %xmm1, %ymm0

   /* ================================================================
      Outer loop over i = 0 .. m-1
      ================================================================ */
   xor     %r12, %r12        /* i = 0 */
.L_outer_i:
   cmp     %rbp, %r12
   jge     .L_outer_done

   /* ------------------------------------------------------------
      Prepare pointers for current row i
      A column-i elements (rows i+1 .. m-1) start at
          A + (i+1)*m + i
      B row-i      starts at B + i*n
      ------------------------------------------------------------ */
   lea     1(%r12), %rax                 /* i+1 */
   imul    %rbp, %rax                    /* (i+1)*m */
   add     %r12, %rax                    /* +i */
   lea     (%r15,%rax,8), %rsi           /* rsi = &A[(i+1)*m + i] */

   imul    %r14, %r12
   lea     (%r13,%r12,8), %rdi           /* rdi = &B[i*n]   (dest row) */
   mov     %r12, %rbx                    /* keep i*n in rbx */

   /* ================================================================
      Middle loop over j = 0 .. n-1   (process 4 columns at a time)
      ================================================================ */
   xor     %rcx, %rcx                    /* j = 0 */
.L_middle_j4:
   lea     (%rcx,%rcx,4), %rax           /* 5*j for stride calculations not needed */
   cmp     %r14, %rcx
   jge     .L_middle_j4_done

   /* Check if 4 columns remain */
   lea     4(%rcx), %rdx
   cmp     %r14, %rdx
   jg      .L_middle_j1                  /* fewer than 4 left */

   /* ---- Vectorised: 4 columns (j .. j+3) -------------------------- */
   /* Load B[i, j..j+3] */
   vmovupd (%rdi,%rcx,8), %ymm1          /* B[i, j:j+3] */

   /* Inner loop k = i+1 .. m-1 */
   mov     %rbp, %r8
   sub     %r12, %r8                     /* m - (i+1) */
   dec     %r8                           /* m - i - 2  =>  count of k */
   test    %r8, %r8
   jle     .L_store_vec4                 /* no k iterations */

   xor     %r9, %r9                      /* k offset = 0 */
   vxorpd  %ymm2, %ymm2, %ymm2           /* accumulator = 0 */
.L_inner_k_vec4:
   /* Load A[k,i] (scalar) and broadcast */
   vmovsd  (%rsi,%r9,8), %xmm3
   vbroadcastsd %xmm3, %ymm3

   /* Load B[k, j..j+3] */
   vmovupd (%r13,%rbx,8), %ymm4          /* B[k, j:j+3] using rbx = k*n */

   /* FMA: acc += A[k,i] * B[k, j:j+3] */
   vfmadd231pd %ymm4, %ymm3, %ymm2

   add     $1, %r9
   add     %r14, %rbx                    /* rbx += n  (next k row) */
   dec     %r8
   jg      .L_inner_k_vec4

   /* Restore rbx to i*n for next column group */
   sub     %r14, %rbx                    /* undo last add */
   /* actually easier: rbx holds k*n of last iteration; recompute */
   imul    %r14, %r12
   mov     %r12, %rbx

.L_store_vec4:
   /* acc now holds sum_{k} A[k,i]*B[k,j:j+3] */
   vaddpd  %ymm1, %ymm2, %ymm2           /* + B[i, j:j+3] */
   vmulpd  %ymm0, %ymm2, %ymm2           /* * α */
   vmovupd %ymm2, (%rdi,%rcx,8)          /* store B[i, j:j+3] */

   add     $4, %rcx
   jmp     .L_middle_j4

   /* ---- Scalar remainder: 1 column -------------------------------- */
.L_middle_j1:
   cmp     %r14, %rcx
   jge     .L_middle_done

   /* Load B[i, j] */
   vmovsd  (%rdi,%rcx,8), %xmm1

   /* Inner loop k = i+1 .. m-1 */
   mov     %rbp, %r8
   sub     %r12, %r8
   dec     %r8
   test    %r8, %r8
   jle     .L_store_scalar1

   xor     %r9, %r9
   vxorpd  %xmm2, %xmm2, %xmm2
.L_inner_k_scalar1:
   vmovsd  (%rsi,%r9,8), %xmm3           /* A[k,i] */
   vmovsd  (%r13,%rbx,8), %xmm4          /* B[k,j] */
   vmulsd  %xmm4, %xmm3, %xmm3
   vaddsd  %xmm3, %xmm2, %xmm2

   add     $1, %r9
   add     %r14, %rbx
   dec     %r8
   jg      .L_inner_k_scalar1

   imul    %r14, %r12
   mov     %r12, %rbx

.L_store_scalar1:
   vaddsd  %xmm1, %xmm2, %xmm2
   vmulsd  %xmm0, %xmm2, %xmm2
   vmovsd  %xmm2, (%rdi,%rcx,8)

   add     $1, %rcx
   jmp     .L_middle_j1

.L_middle_done:
   /* next i */
   add     $1, %r12
   jmp     .L_outer_i

.L_outer_done:
   pop     %r15
   pop     %r14
   pop     %r13
   pop     %r12
   pop     %rbx
   pop     %rbp
   ret

   .size   trmm, .-trmm
