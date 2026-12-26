.section .text
.globl mvt
.type mvt, @function
mvt:
    pushq %rbp
    movq %rsp, %rbp

    /* Arguments:
       rdi = n
       rsi = x1
       rdx = x2
       rcx = y_1
       r8  = y_2
       r9  = A
    */

    movq %rdi, %r11          # r11 = n

    /* ---------------------------------------------------------
     * First double loop: x1[i] += sum_j A[i*n+j] * y_1[j]
     * -------------------------------------------------------*/
    xorq %rax, %rax          # i = 0
.Loop_i_outer:
    cmpq %r11, %rax
    jge .Loop_i_outer_done

    /* Initialize accumulators for x1[i] */
    vxorpd %ymm0, %ymm0, %ymm0   # sum0
    vxorpd %ymm1, %ymm1, %ymm1   # sum1
    vxorpd %ymm2, %ymm2, %ymm2   # sum2
    vxorpd %ymm3, %ymm3, %ymm3   # sum3

    /* r10 = A + i*n*8 */
    movq %rax, %r10
    imulq %r11, %r10
    shlq $3, %r10
    addq %r9, %r10

    xorq %rcx, %rcx          # j = 0
.Loop_j_inner:
    cmpq %r11, %rcx
    jge .Loop_j_inner_done

    /* Process 4 columns at a time */
    cmpq %r11, %rcx
    ja .Loop_j_inner_done    # not needed but safe

    /* Check if at least 4 elements remain */
    leaq 4(%rcx), %rdx
    cmpq %r11, %rdx
    jg .Loop_j_tail

    /* Vectorized load: 4 elements from A row and y_1 */
    vmovupd (%r10,%rcx,8), %ymm4       # A[i, j:j+3]
    vmovupd (%rsi,%rcx,8), %ymm5       # y_1[j:j+3]  -- wait, y_1 is in rcx register! Conflict.
    /* Fix: y_1 is in rcx (5th arg), but we are using rcx as loop index. Need to save y_1 pointer. */
    /* Let's restart with proper register allocation. */

    /* We need to save y_1 and y_2 pointers because rcx and r8 are used for loops. */
    /* Let's use callee-saved registers for array pointers. */

    /* Better register allocation:
       r12 = y_1
       r13 = y_2
       r14 = A
       r15 = n
       rbp = base pointer
       Use rbx, r12-r15 as callee-saved.
    */

    /* We'll rewrite with proper prologue saving callee-saved regs. */
    jmp .Restart

.Restart:
    /* Prologue with callee-saved registers */
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r15          # r15 = n
    movq %rsi, %rbx          # rbx = x1
    movq %rdx, %r12          # r12 = x2
    movq %rcx, %r13          # r13 = y_1
    movq %r8, %r14           # r14 = y_2
    movq %r9, %rbp           # rbp = A (reuse rbp, but we pushed old rbp? Actually we pushed rbx,r12,r13,r14,r15. rbp is callee-saved but we can use it if we save/restore. Let's use rbp for A and not use frame pointer.)
    /* Actually, we can use rbp as general register if we don't need frame pointer. But we already pushed rbp? No, we didn't push rbp in the new prologue. We only pushed rbx,r12,r13,r14,r15. So rbp is free. */
    /* But we need a frame pointer? Not required. Let's use rbp for A. */

    /* ---------------------------------------------------------
     * First loop: x1[i] += A[i,:] * y_1
     * -------------------------------------------------------*/
    xorq %rax, %rax          # i = 0
.Loop_i1:
    cmpq %r15, %rax
    jge .Loop_i1_done

    vxorpd %ymm0, %ymm0, %ymm0   # sum0
    vxorpd %ymm1, %ymm1, %ymm1   # sum1
    vxorpd %ymm2, %ymm2, %ymm2   # sum2
    vxorpd %ymm3, %ymm3, %ymm3   # sum3

    /* r10 = A + i*n*8 */
    movq %rax, %r10
    imulq %r15, %r10
    shlq $3, %r10
    addq %rbp, %r10          # r10 = &A[i*n]

    xorq %rcx, %rcx          # j = 0
.Loop_j1:
    cmpq %r15, %rcx
    jge .Loop_j1_done

    /* Check if 4 elements remain */
    leaq 4(%rcx), %rdx
    cmpq %r15, %rdx
    jg .Loop_j1_tail

    /* Vector loads */
    vmovupd (%r10,%rcx,8), %ymm4       # A[i, j..j+3]
    vmovupd (%r13,%rcx,8), %ymm5       # y_1[j..j+3]

    vmulpd %ymm5, %ymm4, %ymm4         # A * y_1
    vaddpd %ymm4, %ymm0, %ymm0         # accumulate in sum0

    addq $4, %rcx
    jmp .Loop_j1

.Loop_j1_tail:
    /* Scalar cleanup for remaining 1-3 elements */
    movsd (%r10,%rcx,8), %xmm4
    mulsd (%r13,%rcx,8), %xmm4
    addsd %xmm4, %xmm0
    incq %rcx
    cmpq %r15, %rcx
    jl .Loop_j1_tail

.Loop_j1_done:
    /* Horizontal sum of ymm0 */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    /* xmm0[0] has sum */

    /* Add to x1[i] */
    addsd (%rbx,%rax,8), %xmm0
    movsd %xmm0, (%rbx,%rax,8)

    incq %rax
    jmp .Loop_i1

.Loop_i1_done:

    /* ---------------------------------------------------------
     * Second loop: x2[i] += A[:,i]^T * y_2  (i.e., A[j*n+i] * y_2[j])
     * -------------------------------------------------------*/
    xorq %rax, %rax          # i = 0
.Loop_i2:
    cmpq %r15, %rax
    jge .Loop_i2_done

    vxorpd %ymm0, %ymm0, %ymm0   # sum

    xorq %rcx, %rcx          # j = 0
.Loop_j2:
    cmpq %r15, %rcx
    jge .Loop_j2_done

    leaq 4(%rcx), %rdx
    cmpq %r15, %rdx
    jg .Loop_j2_tail

    /* Load 4 elements of y_2 */
    vmovupd (%r14,%rcx,8), %ymm5       # y_2[j..j+3]

    /* Load A[j*n + i] for j..j+3 (strided load) */
    /* We'll do scalar loads and insert into ymm4 */
    /* Since AVX2 doesn't have strided load, we do scalar */
    movsd (%rbp,%rcx,8), %xmm4         # A[j*n + i] -- wait, A is row-major: A[j*n + i]
    /* Need to compute address: A + (j*n + i)*8 */
    /* rbp = A base. For each j, address = rbp + (j*n + i)*8 */
    /* We can precompute stride = n*8 */
    /* Let's use a different approach: compute base for each j in loop */

    /* Actually, we can vectorize by loading 4 consecutive rows at same column i.
     * Addresses: A + (j*n + i)*8, A + ((j+1)*n + i)*8, ...
     * These are separated by n*8 bytes. Not contiguous.
     * We'll use scalar loads with vinsertf128 or just scalar loop. */

    /* For simplicity and correctness, use scalar loop for second part. */
    /* But we can still unroll 4x with scalar loads. */

    jmp .Loop_j2_scalar

.Loop_j2_tail:
    /* Scalar cleanup */
    movsd (%rbp,%rcx,8), %xmm4         # Wrong address! Need j*n + i.
    /* Let's do proper scalar loop for entire second part. */
    jmp .Loop_j2_scalar

.Loop_j2_scalar:
    /* Scalar loop for second matrix-vector multiply */
    vxorpd %xmm0, %xmm0, %xmm0         # sum scalar
    xorq %rcx, %rcx
.Loop_j2_s:
    cmpq %r15, %rcx
    jge .Loop_j2_s_done

    /* Compute A[j*n + i] */
    movq %rcx, %r10
    imulq %r15, %r10
    addq %rax, %r10
    shlq $3, %r10
    movsd (%rbp,%r10), %xmm1           # A[j*n + i]
    mulsd (%r14,%rcx,8), %xmm1         # * y_2[j]
    addsd %xmm1, %xmm0

    incq %rcx
    jmp .Loop_j2_s

.Loop_j2_s_done:
    /* Add to x2[i] */
    addsd (%r12,%rax,8), %xmm0
    movsd %xmm0, (%r12,%rax,8)

    incq %rax
    jmp .Loop_i2

.Loop_i2_done:

    /* Epilogue */
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size mvt, .-mvt
