.section .text
.globl mvt
.type mvt, @function
mvt:
    /* Save callee-saved registers */
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* Arguments (System V AMD64 ABI):
       rdi = n
       rsi = x1
       rdx = x2
       rcx = y_1
       r8  = y_2
       r9  = A
    */
    movq %rdi, %r15          # r15 = n
    movq %rsi, %rbx          # rbx = x1
    movq %rdx, %r12          # r12 = x2
    movq %rcx, %r13          # r13 = y_1
    movq %r8,  %r14          # r14 = y_2
    movq %r9,  %rbp          # rbp = A (base address)

    /* Precompute row stride in bytes: n * 8 */
    movq %r15, %rax
    shlq $3, %rax
    movq %rax, %r10          # r10 = row_stride_bytes = n*8

    /* ============================================================
     * First loop nest: x1[i] += sum_j A[i*n + j] * y_1[j]
     * ===========================================================*/
    xorq %rax, %rax          # i = 0
.Loop_i1:
    cmpq %r15, %rax
    jge .Loop_i1_done

    /* Initialize 4 accumulators (256-bit each = 4 doubles) */
    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

    /* Address of A[i,0] = A + i * row_stride */
    movq %rax, %r11
    imulq %r15, %r11         # r11 = i * n
    shlq $3, %r11            # r11 = i * n * 8
    addq %rbp, %r11          # r11 = &A[i*n]

    xorq %rcx, %rcx          # j = 0
.Loop_j1:
    cmpq %r15, %rcx
    jge .Loop_j1_done

    /* Check if 4 elements remain */
    leaq 4(%rcx), %rdx
    cmpq %r15, %rdx
    jg .Loop_j1_tail

    /* Vector loads: 4 doubles from A row and y_1 */
    vmovupd (%r11,%rcx,8), %ymm4       # A[i, j..j+3]
    vmovupd (%r13,%rcx,8), %ymm5       # y_1[j..j+3]

    vmulpd %ymm5, %ymm4, %ymm4         # A * y_1
    vaddpd %ymm4, %ymm0, %ymm0         # accumulate

    addq $4, %rcx
    jmp .Loop_j1

.Loop_j1_tail:
    /* Scalar cleanup for remaining 1-3 elements */
    movsd (%r11,%rcx,8), %xmm4
    mulsd (%r13,%rcx,8), %xmm4
    addsd %xmm4, %xmm0
    incq %rcx
    cmpq %r15, %rcx
    jl .Loop_j1_tail

.Loop_j1_done:
    /* Horizontal sum of ymm0 (4 doubles) */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    /* xmm0[0] now holds the sum */

    /* Add to x1[i] and store back */
    addsd (%rbx,%rax,8), %xmm0
    movsd %xmm0, (%rbx,%rax,8)

    incq %rax
    jmp .Loop_i1

.Loop_i1_done:

    /* ============================================================
     * Second loop nest: x2[i] += sum_j A[j*n + i] * y_2[j]
     * (Column access: strided by row_stride)
     * ===========================================================*/
    xorq %rax, %rax          # i = 0
.Loop_i2:
    cmpq %r15, %rax
    jge .Loop_i2_done

    vxorpd %xmm0, %xmm0, %xmm0   # scalar accumulator

    xorq %rcx, %rcx          # j = 0
.Loop_j2:
    cmpq %r15, %rcx
    jge .Loop_j2_done

    /* Compute address of A[j*n + i] = A + (j*n + i)*8
       = A + j*(n*8) + i*8 = rbp + j*r10 + rax*8 */
    leaq (%rbp,%rcx,8), %r11     # r11 = A + j*8 (temp)
    imulq %r15, %r11             # r11 = (A + j*8) * n  -- WRONG
    /* Correct: address = rbp + rcx*r10 + rax*8 */
    movq %rcx, %r11
    imulq %r10, %r11             # r11 = j * row_stride
    addq %rbp, %r11              # r11 = A + j*row_stride
    addq %rax, %r11              # r11 = A + j*row_stride + i
    shlq $3, %r11                # r11 = (A + j*row_stride + i)*8  -- WRONG, r10 already has *8
    /* r10 = n*8. So j*r10 = j*n*8. Address = rbp + j*r10 + rax*8 */
    movq %rcx, %r11
    imulq %r10, %r11             # r11 = j * (n*8)
    addq %rbp, %r11              # r11 = A + j*n*8
    leaq (%r11,%rax,8), %r11     # r11 = A + j*n*8 + i*8 = &A[j*n + i]

    movsd (%r11), %xmm1          # A[j*n + i]
    mulsd (%r14,%rcx,8), %xmm1   # * y_2[j]
    addsd %xmm1, %xmm0

    incq %rcx
    jmp .Loop_j2

.Loop_j2_done:
    /* Add to x2[i] and store back */
    addsd (%r12,%rax,8), %xmm0
    movsd %xmm0, (%r12,%rax,8)

    incq %rax
    jmp .Loop_i2

.Loop_i2_done:

    /* Restore callee-saved registers and return */
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size mvt, .-mvt
