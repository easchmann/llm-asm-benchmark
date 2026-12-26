.section .text
.balign 16
.globl trmm
.type trmm, @function
trmm:
    /* Register usage (System V AMD64 ABI):
       rdi = m (long)
       rsi = n (long)
       rdx = alpha (double) [by value]
       rcx = A (const double*)
       r8  = B (double*)

       We need to preserve rbx, rbp, r12-r15.
    */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Save arguments in non-volatile registers */
    movq    %rdi, %r12        /* r12 = m */
    movq    %rsi, %r13        /* r13 = n */
    movq    %rcx, %r14        /* r14 = A */
    movq    %r8,  %r15        /* r15 = B */

    /* Broadcast alpha to a YMM register */
    vmovsd  %xmm0, %xmm1
    vbroadcastsd %xmm1, %ymm0      /* ymm0 = [alpha, alpha, alpha, alpha] */

    /* Pre-compute strides in bytes:
       A_stride = m * 8
       B_stride = n * 8
    */
    leaq    (%r12,%r12,8), %rax     /* rax = m*9? no, m*8 = m<<3 */
    salq    $3, %rax                /* rax = m * 8 (A row stride in bytes) */
    movq    %rax, %rbp              /* rbp = A_stride */

    leaq    (%r13,%r13,8), %rax
    salq    $3, %rax                /* rax = n * 8 (B row stride in bytes) */
    movq    %rax, %rbx              /* rbx = B_stride */

    /* Check if n >= 4 for vectorization. We will use a scalar fallback for n < 4.
       However, the loop structure is easier if we handle the vector part and then
       a scalar epilogue. We'll process columns in chunks of 4.
    */

    /* Outer loop: i from 0 to m-1 */
    xorq    %rdi, %rdi              /* rdi = i = 0 */
.outer_loop:
    cmpq    %r12, %rdi
    jge     .outer_end

    /* Load B[i, 0..n-1] into a temporary buffer? No, we accumulate in registers.
       We process columns j in chunks of 4 (vector) and then remainder (scalar).
       For each chunk, we need to compute sum_{k=i+1}^{m-1} A[k,i] * B[k, j:j+3]
    */

    /* Pointer to A[i+1, i] (first element of column i below diagonal) */
    /* A[k*m + i] -> base A + (k*m + i)*8 = A + k*A_stride + i*8 */
    movq    %r14, %rax              /* rax = A base */
    addq    %rdi, %rax              /* rax += i */
    salq    $3, %rax                /* rax *= 8 -> byte offset of A[0,i] */
    addq    %r14, %rax              /* rax = &A[0][i] */
    addq    %rbp, %rax              /* rax = &A[1][i] (k=i+1) */
    /* Now rax points to A[(i+1)*m + i] */
    movq    %rax, %r8               /* r8 = current A element pointer (for k loop) */

    /* Pointer to B[i, 0] */
    movq    %r15, %rax              /* rax = B base */
    imulq   %rdi, %rbx, %rdx        /* rdx = i * B_stride (i * n * 8) */
    addq    %rdx, %rax              /* rax = &B[i][0] */
    movq    %rax, %r9               /* r9 = base of B[i] row */

    /* Number of k iterations: m - i - 1 */
    movq    %r12, %rax
    subq    %rdi, %rax
    subq    $1, %rax                /* rax = m - i - 1 */
    testq   %rax, %rax
    jle     .no_k_loop              /* if m-i-1 <= 0, skip k loop */

    /* We will process columns in chunks of 4 using AVX (ymm registers).
       We need to handle the case where n is not a multiple of 4.
       Let's set up the vector loop for j = 0, 4, 8, ... < n
    */

    /* Clear accumulation registers for the first chunk.
       We'll process 4 columns at a time.
       We need to iterate j_vec from 0 to n-4 step 4.
       Inside, we iterate k from i+1 to m-1.
    */

    /* We'll use ymm1-ymm4 for accumulators (4 chunks? no, one chunk at a time).
       Actually, we can process one chunk of 4 columns completely before moving to next chunk.
       This requires loading B[k, j:j+3] for each k.
       Since n is runtime, we need an inner loop over j_vec.
    */

    /* Let's structure as:
       for j_vec = 0; j_vec <= n-4; j_vec += 4
           ymm_acc = 0
           for k = i+1; k < m; k++
               load A[k,i] (scalar)
               broadcast to ymm
               load B[k, j_vec] (ymm)
               fmadd
           store ymm_acc to B[i, j_vec]
       then handle remainder columns j = n - (n%4) .. n-1 scalar.
    */

    /* We need a register for n (r13), B_stride (rbx), A_stride (rbp).
       r8 = A[k,i] pointer (updated per k)
       r9 = B[i] base
       r10 = j_vec offset (bytes)
       r11 = loop counters
    */

    /* Vector column loop */
    xorq    %r10, %r10              /* r10 = j_vec = 0 */
    movq    %r13, %r11              /* r11 = n */
    subq    $4, %r11                /* r11 = n - 4 */
    jl      .vector_col_done        /* if n < 4, skip vector loop */

.vector_col_loop:
    /* Initialize accumulator to zero */
    vxorpd  %ymm1, %ymm1, %ymm1

    /* Save current A pointer for k loop start */
    movq    %r8, %rax               /* rax = &A[i+1, i] */
    /* k loop count in rcx */
    movq    %r12, %rcx
    subq    %rdi, %rcx
    subq    $1, %rcx                /* rcx = m - i - 1 */
.k_loop_vec:
    /* Load A[k,i] from [rax] */
    vmovsd  (%rax), %xmm2
    vbroadcastsd %xmm2, %ymm2       /* ymm2 = A[k,i] * 4 */

    /* Load B[k, j_vec] from B + k*B_stride + j_vec*8 */
    /* B[k] base = B + k * B_stride */
    /* We have r15 = B base, rbx = B_stride */
    /* k index: we can compute from rax? Better to keep a k counter.
       We have rcx counting down. Let's use a separate register for k index or compute address.
       Address of B[k, j_vec] = B + k * B_stride + j_vec * 8
       We have r9 = B[i] base = B + i * B_stride.
       B[k] base = B + k * B_stride = r9 + (k - i) * B_stride.
       But we are iterating k from i+1 upwards.
       Let's keep a pointer to current B row for k.
    */
    /* Instead, let's set up a pointer to B[k, j_vec] before k loop and increment by B_stride each iteration.
       Before k loop: k = i+1.
       B[k, j_vec] address = B + (i+1)*B_stride + j_vec*8 = r9 + B_stride + j_vec*8.
    */
    /* We need to do this inside the j_vec loop because j_vec changes.
       So we compute the start pointer for this j_vec.
    */
    /* Actually, we can compute it once per j_vec iteration. */
    /* We'll move the B pointer setup outside the k loop but inside j_vec loop. */

    /* This is getting register-heavy. Let's reorganize.

       Registers:
       r12 = m
       r13 = n
       r14 = A base
       r15 = B base
       rbp = A_stride (m*8)
       rbx = B_stride (n*8)
       rdi = i
       r8  = A_col_ptr (A[i+1, i])
       r9  = B_i_base (B[i, 0])
       r10 = j_vec (columns processed, multiple of 4)
       r11 = n - 4 (limit for j_vec)
       rcx = k loop counter
       rax, rdx = temporaries
       ymm0 = alpha broadcast
       ymm1 = accumulator
       ymm2 = broadcast A[k,i]
       ymm3 = B[k, j_vec] load
    */

    /* We need to compute B_k_ptr = B + (i+1)*B_stride + j_vec*8 for each j_vec.
       Let's do it inside .vector_col_loop before k loop.
    */

    /* Re-do .vector_col_loop with proper setup */
    jmp     .vector_col_loop_start

.vector_col_loop:
    /* Top of loop for next j_vec */
    addq    $4, %r10                /* j_vec += 4 */
.vector_col_loop_start:
    cmpq    %r11, %r10
    jg      .vector_col_done

    /* Clear accumulator */
    vxorpd  %ymm1, %ymm1, %ymm1

    /* Compute B_k_start = B + (i+1)*B_stride + j_vec*8
       = r9 + rbx + r10*8
    */
    leaq    (%r9, %rbx, 1), %rax    /* rax = B[i+1, 0] */
    leaq    (%rax, %r10, 8), %rax   /* rax = B[i+1, j_vec] */
    movq    %rax, %rdx              /* rdx = current B row pointer for this j_vec */

    /* Reset A pointer for k loop */
    movq    %r8, %rax               /* rax = &A[i+1, i] */

    /* k loop counter */
    movq    %r12, %rcx
    subq    %rdi, %rcx
    subq    $1, %rcx                /* rcx = m - i - 1 */

.k_loop_vec:
    /* Load A[k,i] */
    vmovsd  (%rax), %xmm2
    vbroadcastsd %xmm2, %ymm2

    /* Load B[k, j_vec] */
    vmovupd (%rdx), %ymm3

    /* Accumulate: ymm1 += ymm2 * ymm3 */
    vfmadd231pd %ymm2, %ymm3, %ymm1

    /* Next k: increment A pointer by A_stride, B pointer by B_stride */
    addq    %rbp, %rax
    addq    %rbx, %rdx

    decq    %rcx
    jnz     .k_loop_vec

    /* After k loop, store accumulator to B[i, j_vec] */
    vmovupd %ymm1, (%r9, %r10, 8)

    jmp     .vector_col_loop

.vector_col_done:
    /* Scalar remainder for columns j = r10 to n-1 */
    movq    %r10, %rcx              /* rcx = j_start */
    cmpq    %r13, %rcx
    jge     .scalar_done

.scalar_col_loop:
    /* Accumulate for column rcx */
    vxorpd  %xmm1, %xmm1, %xmm1     /* scalar accumulator */

    /* A pointer */
    movq    %r8, %rax
    /* B pointer for this column: B[i+1, rcx] */
    leaq    (%r9, %rbx, 1), %rdx    /* B[i+1, 0] */
    leaq    (%rdx, %rcx, 8), %rdx   /* B[i+1, rcx] */

    /* k loop counter */
    movq    %r12, %r11
    subq    %rdi, %r11
    subq    $1, %r11                /* r11 = m - i - 1 */
    testq   %r11, %r11
    jle     .scalar_k_done

.scalar_k_loop:
    vmovsd  (%rax), %xmm2           /* A[k,i] */
    vmovsd  (%rdx), %xmm3           /* B[k, rcx] */
    vmulsd  %xmm2, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm1, %xmm1

    addq    %rbp, %rax
    addq    %rbx, %rdx
    decq    %r11
    jnz     .scalar_k_loop

.scalar_k_done:
    /* Store to B[i, rcx] */
    vmovsd  %xmm1, (%r9, %rcx, 8)

    incq    %rcx
    cmpq    %r13, %rcx
    jl      .scalar_col_loop

.scalar_done:
    /* Now multiply B[i, 0..n-1] by alpha */
    /* We can do this vectorized for the whole row */
    /* B[i] base = r9, length n */
    /* Use ymm0 (alpha) */
    xorq    %rcx, %rcx              /* rcx = j = 0 */
    movq    %r13, %r11
    subq    $4, %r11
    jl      .alpha_scalar

.alpha_vec_loop:
    vmovupd (%r9, %rcx, 8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r9, %rcx, 8)
    addq    $4, %rcx
    cmpq    %r11, %rcx
    jle     .alpha_vec_loop

.alpha_scalar:
    cmpq    %r13, %rcx
    jge     .alpha_done
.alpha_scalar_loop:
    vmovsd  (%r9, %rcx, 8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r9, %rcx, 8)
    incq    %rcx
    cmpq    %r13, %rcx
    jl      .alpha_scalar_loop

.alpha_done:
    /* Next i */
    incq    %rdi
    jmp     .outer_loop

.no_k_loop:
    /* m - i - 1 <= 0, so no k loop. Just scale B[i] by alpha.
       B[i] base = r9 = B + i * B_stride.
       We need to compute r9 here because we skipped the setup.
    */
    movq    %r15, %r9
    imulq   %rdi, %rbx, %rax
    addq    %rax, %r9
    jmp     .alpha_done

.outer_end:
    /* Restore registers and return */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size trmm, .-trmm
