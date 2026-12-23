.section .text
.globl trmv
.type trmv, @function
.align 16
trmv:
    /* 
     * void trmv(long n, const double *L, const double *x, double *y)
     * 
     * System V AMD64 calling convention:
     *   rdi = n
     *   rsi = L
     *   rdx = x
     *   rcx = y
     *
     * We use the following register assignment:
     *   r9  = n (row count)
     *   r10 = stride (n*8 bytes)
     *   r11 = i (row index)
     *   r8  = row_ptr (current row start in L)
     *   rsi = L base (constant)
     *   r12 = x base (saved, callee-saved)
     *   rcx = y base (constant)
     *   rdi = limit (i+1) for inner loop
     *   rax = j (inner loop index)
     *   rdx = temporary (used for j+4 comparison)
     *
     * Vector registers (all caller-saved):
     *   ymm0 = accumulator (4 partial sums)
     *   ymm1, ymm2 = loaded vectors from L and x
     *   ymm3 = product vector (for non-FMA multiply-add)
     *   ymm4 = remainder products
     *   xmm5 = temporary scalar product
     */

    push    %r12                    // save callee-saved r12
    mov     %r12, %rdx              // r12 = x base
    mov     %rdi, %r9               // r9 = n
    lea     (%rdi,%rdi,8), %r10     // r10 = n*8 (stride in bytes)
    mov     %rsi, %r8               // r8 = row_ptr = L
    xor     %r11, %r11              // r11 = i = 0

.outer_loop:
    cmp     %r9, %r11
    jge     .done                   // if i >= n, exit

    mov     %r11, %rdi
    inc     %rdi                    // rdi = limit = i+1
    xor     %rax, %rax              // rax = j = 0
    vxorpd  %ymm0, %ymm0, %ymm0     // clear accumulator (4 partial sums)

.inner_vector_loop:
    cmp     %rdi, %rax
    jge     .inner_done             // if j >= limit, done with row

    lea     4(%rax), %rdx           // rdx = j+4
    cmp     %rdi, %rdx
    jg      .inner_scalar           // if j+4 > limit, handle remainder

    // Load 4 doubles from L[row_ptr + j*8] and x[j*8]
    vmovupd (%r8,%rax,8), %ymm1
    vmovupd (%r12,%rax,8), %ymm2
    // Multiply and accumulate: ymm0 += ymm1 * ymm2
    vmulpd  %ymm1, %ymm2, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0

    add     $4, %rax                // j += 4
    jmp     .inner_vector_loop

.inner_scalar:
    // Handle 1, 2, or 3 remaining elements.
    // Build a vector ymm4 with products in the correct lanes (0,1,2).
    vxorpd  %ymm4, %ymm4, %ymm4
    vxorpd  %xmm5, %xmm5, %xmm5     // zero xmm5 (high 64 bits stay zero)

    cmp     %rdi, %rax
    jge     .add_remainder

    // First remainder element -> lane 0
    vmovsd  (%r8,%rax,8), %xmm5
    vmulsd  (%r12,%rax,8), %xmm5, %xmm5
    vmovsd  %xmm5, %xmm4            // xmm4 = low 128 of ymm4, sets lane 0
    inc     %rax
    cmp     %rdi, %rax
    jge     .add_remainder

    // Second remainder element -> lane 1
    vmovsd  (%r8,%rax,8), %xmm5
    vmulsd  (%r12,%rax,8), %xmm5, %xmm5
    vunpcklpd %xmm5, %xmm4, %xmm4   // xmm4 = [prod0, prod1]
    inc     %rax
    cmp     %rdi, %rax
    jge     .add_remainder

    // Third remainder element -> lane 2
    vmovsd  (%r8,%rax,8), %xmm5
    vmulsd  (%r12,%rax,8), %xmm5, %xmm5
    vinsertf128 $1, %xmm5, %ymm4, %ymm4  // high 128 = [prod2, 0]
    inc     %rax

.add_remainder:
    vaddpd  %ymm4, %ymm0, %ymm0     // add remainder products to partial sums

.inner_done:
    // Horizontal sum of the 4 partial sums in ymm0
    vextractf128 $1, %ymm0, %xmm1   // xmm1 = high 128 (sum2, sum3)
    vaddpd  %xmm1, %xmm0, %xmm0     // xmm0 = [sum0+sum2, sum1+sum3]
    vhaddpd %xmm0, %xmm0, %xmm0     // xmm0 = [total, total]
    vmovsd  %xmm0, (%rcx,%r11,8)    // y[i] = total

    // Advance to next row
    add     %r10, %r8               // row_ptr += stride
    inc     %r11                    // i++
    jmp     .outer_loop

.done:
    pop     %r12
    ret

.size trmv, .-trmv
