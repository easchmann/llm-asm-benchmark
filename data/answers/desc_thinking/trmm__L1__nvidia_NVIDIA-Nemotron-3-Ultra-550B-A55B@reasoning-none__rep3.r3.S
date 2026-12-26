/* ==========================================================================
   trmm : BLAS-like operation  B <- alpha * ( B + A * B )
   A is m x m unit lower triangular, B is m x n, both row-major, double.
   ------------------------------------------------------------
   Pseudocode:
       for i = 0 .. m-1
           for j = 0 .. n-1
               sum = B[i,j]
               for k = i+1 .. m-1
                   sum += A[k,i] * B[k,j]
               B[i,j] = alpha * sum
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

   /* broadcast alpha to YMM0 */
   vbroadcastsd %xmm0, %ymm0

   /* ================================================================
      Outer loop over i = 0 .. m-1
      ================================================================ */
   xor     %r12, %r12        /* i = 0 */
.L_outer_i:
   cmp     %rbp, %r12
   jge     .L_outer_done

   /* Save i in r10 */
   mov     %r12, %r10

   /* rsi = &A[(i+1)*m + i] */
   lea     1(%r10), %rax
   imul    %rbp, %rax
   add     %r10, %rax
   lea     (%r15,%rax,8), %rsi

   /* rdi = &B[i*n], rbx = i*n */
   imul    %r14, %r10
   mov     %r10, %rbx
   lea     (%r13,%rbx,8), %rdi

   /* k_count = m - i - 1 (in r11) */
   mov     %rbp, %r11
   sub     %r12, %r11
   dec     %r11

   xor     %rcx, %rcx        /* j = 0 */
.L_middle_j4:
   cmp     %r14, %rcx
   jge     .L_middle_done

   lea     4(%rcx), %rdx
   cmp     %r14, %rdx
   jg      .L_middle_j1

   /* ---- Vectorised: 4 columns ---- */
   vmovupd (%rdi,%rcx,8), %ymm1  /* B[i, j:j+3] */

   test    %r11, %r11
   jle     .L_store_vec4

   vxorpd  %ymm2, %ymm2, %ymm2   /* acc = 0 */
   xor     %r9, %r9              /* k_offset = 0 */
   mov     %rbx, %r8             /* r8 = k*n (starts at (i+1)*n) */
   add     %r14, %r8

.L_inner_k_vec4:
   /* Load A[k,i] */
   vmovsd  (%rsi,%r9,8), %xmm3
   vbroadcastsd %xmm3, %ymm3

   /* Load B[k, j:j+3] */
   vmovupd (%r13,%r8,8), %ymm4

   vfmadd231pd %ymm4, %ymm3, %ymm2

   add     $1, %r9
   add     %r14, %r8             /* next k row */
   dec     %r11
   jg      .L_inner_k_vec4

   /* Restore r11 for next j-group */
   mov     %rbp, %r11
   sub     %r12, %r11
   dec     %r11

.L_store_vec4:
   vaddpd  %ymm1, %ymm2, %ymm2
   vmulpd  %ymm0, %ymm2, %ymm2
   vmovupd %ymm2, (%rdi,%rcx,8)

   add     $4, %rcx
   jmp     .L_middle_j4

.L_middle_j1:
   cmp     %r14, %rcx
   jge     .L_middle_done

   vmovsd  (%rdi,%rcx,8), %xmm1

   test    %r11, %r11
   jle     .L_store_scalar1

   vxorpd  %xmm2, %xmm2, %xmm2
   xor     %r9, %r9
   mov     %rbx, %r8
   add     %r14, %r8

.L_inner_k_scalar1:
   vmovsd  (%rsi,%r9,8), %xmm3   /* A[k,i] */
   vmovsd  (%r13,%r8,8), %xmm4   /* B[k,j] */
   vmulsd  %xmm4, %xmm3, %xmm3
   vaddsd  %xmm3, %xmm2, %xmm2

   add     $1, %r9
   add     %r14, %r8
   dec     %r11
   jg      .L_inner_k_scalar1

   mov     %rbp, %r11
   sub     %r12, %r11
   dec     %r11

.L_store_scalar1:
   vaddsd  %xmm1, %xmm2, %xmm2
   vmulsd  %xmm0, %xmm2, %xmm2
   vmovsd  %xmm2, (%rdi,%rcx,8)

   add     $1, %rcx
   jmp     .L_middle_j1

.L_middle_done:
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
