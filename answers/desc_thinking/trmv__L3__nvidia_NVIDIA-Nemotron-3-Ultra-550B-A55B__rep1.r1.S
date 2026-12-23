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
     * Register assignment:
     *   r9  = n
     *   r10 = stride (n*8)
     *   r11 = i (row index)
     *   r8  = row_ptr (current row start in L)
     *   r12 = x base (callee-saved)
     *   rcx = y base
     *   rdi = limit (i+1)
     *   rax = j (inner loop index)
     *   rdx = temporary (j+4)
     *
     * Vector registers (caller-saved):
     *   ymm0 = accumulator (4 partial sums)
     *   ymm1, ymm2 = loaded vectors from L and x
     *   ymm3 = product vector
     *   xmm4 = scalar remainder accumulator
     *   xmm5 = temporary scalar product / high half extract
     */

    push    %r12                    // save callee-saved r12
    mov     %rdx, %r12              // r12 = x base
    mov     %rdi, %r9               // r9 = n
    lea     (,%rdi,8), %r10         // r10 = n*8 (stride in bytes)
    mov     %rsi, %r8               // r8 = row_ptr = L
    xor     %r11, %r11              // r11 = i = 0

.outer_loop:
    cmp     %r9, %r11
    jge     .done                   // if i >= n, exit

    mov     %r11, %rdi
    inc     %rdi                    // rdi = limit = i+1
    xor     %rax, %rax              // rax = j = 0
    vxorpd  %ymm0, %ymm0, %ymm0     // clear vector accumulator
    vxorpd  %xmm4, %xmm4, %xmm4     // clear scalar remainder accumulator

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
    // Handle 1, 2, or 3 remaining elements with scalar code.
    // Accumulate into xmm4.
    cmp     %rdi, %rax
    jge     .add_remainder

    // First remainder element
    vmovsd  (%r8,%rax,8), %xmm5
    vmulsd  (%r12,%rax,8), %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    inc     %rax
    cmp     %rdi, %rax
    jge     .add_remainder

    // Second remainder element
    vmovsd  (%r8,%rax,8), %xmm5
    vmulsd  (%r12,%rax,8), %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    inc     %rax
    cmp     %rdi, %rax
    jge     .add_remainder

    // Third remainder element
    vmovsd  (%r8,%rax,8), %xmm5
    vmulsd  (%r12,%rax,8), %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    inc     %rax

.add_remainder:
    // Horizontal sum of the 4 partial sums in ymm0
    vextractf128 $1, %ymm0, %xmm5   // xmm5 = high 128 (sum2, sum3)
    vaddpd  %xmm5, %xmm0, %xmm0     // xmm0 = [sum0+sum2, sum1+sum3]
    vhaddpd %xmm0, %xmm0, %xmm0     // xmm0 = [total, total]
    // Add scalar remainder
    vaddsd  %xmm4, %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx,%r11,8)    // y[i] = total

    // Advance to next row
    add     %r10, %r8               // row_ptr += stride
    inc     %r11                    // i++
    jmp     .outer_loop

.done:
    pop     %r12
    ret

.size trmv, .-trmv
