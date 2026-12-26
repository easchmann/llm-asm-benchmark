.section .text
.globl trmv
.type trmv, @function
.align 16
trmv:
    /* 
     * void trmv(long n, const double *L, const double *x, double *y)
     * System V AMD64 ABI:
     *   RDI = n
     *   RSI = L
     *   RDX = x
     *   RCX = y
     */
    mov %rdi, %r8           // R8 = rows_left = n
    mov %rsi, %r10          // R10 = row_ptr = L
    mov %rcx, %r11          // R11 = y_ptr = y
    // RDX = x (unchanged)

    /* stride_L = n * 8 bytes */
    mov %r8, %r9
    shl $3, %r9             // R9 = stride_L

    /* row_len starts at 1 */
    mov $1, %rdi            // RDI = row_len

.outer_loop:
    test %r8, %r8
    jz .done

    /* vec_count = row_len / 4 */
    mov %rdi, %rax
    shr $2, %rax            // RAX = vec_count

    /* rem_count = row_len % 4 */
    mov %rdi, %rcx
    and $3, %rcx            // RCX = rem_count

    /* Zero vector accumulator */
    vxorpd %ymm0, %ymm0, %ymm0

    /* Byte offset within the row */
    xor %rsi, %rsi          // RSI = offset = 0

    /* Vectorised loop (4 doubles per iteration) */
    test %rax, %rax
    jz .horizontal_sum

.vector_loop:
    vmovupd (%r10,%rsi), %ymm1      // Load L[i][j..j+3]
    vmovupd (%rdx,%rsi), %ymm2      // Load x[j..j+3]
    vmulpd %ymm2, %ymm1, %ymm1      // Element-wise multiply
    vaddpd %ymm1, %ymm0, %ymm0      // Accumulate
    add $32, %rsi                   // Advance by 4*8 bytes
    dec %rax
    jnz .vector_loop

.horizontal_sum:
    /* Horizontal reduction of YMM0 → scalar in XMM0 (low 64 bits) */
    vextractf128 $1, %ymm0, %xmm1   // High 128 bits → XMM1
    vaddpd %xmm1, %xmm0, %xmm0      // Add low and high halves
    vhaddpd %xmm0, %xmm0, %xmm0     // Horizontal add → sum in low 64 bits

    /* Scalar remainder loop (0–3 elements) */
    test %rcx, %rcx
    jz .store_result

.scalar_loop:
    vmovsd (%r10,%rsi), %xmm1       // Load L element
    vmovsd (%rdx,%rsi), %xmm2       // Load x element
    vmulsd %xmm2, %xmm1, %xmm1      // Multiply
    vaddsd %xmm1, %xmm0, %xmm0      // Accumulate
    add $8, %rsi                    // Advance by 8 bytes
    dec %rcx
    jnz .scalar_loop

.store_result:
    vmovsd %xmm0, (%r11)            // Store y[i]

    /* Advance to next row */
    add %r9, %r10                   // row_ptr += stride_L
    add $8, %r11                    // y_ptr   += 8
    inc %rdi                        // row_len += 1
    dec %r8                         // rows_left--
    jmp .outer_loop

.done:
    ret

.size trmv, .-trmv
