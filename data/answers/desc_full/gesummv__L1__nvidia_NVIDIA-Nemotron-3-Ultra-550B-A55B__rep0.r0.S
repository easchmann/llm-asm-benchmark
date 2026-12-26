.section .text
.globl gesummv
.type gesummv, @function
gesummv:
    /* Save callee-saved registers */
    pushq   %rbx
    pushq   %r12

    /* Register mapping (System V AMD64 ABI):
       rdi = n
       xmm0 = alpha
       xmm1 = beta
       rsi = A
       rdx = B
       rcx = tmp
       r8  = x
       r9  = y
    */

    /* Broadcast alpha and beta to full YMM registers */
    vbroadcastsd    %xmm0, %ymm0          # ymm0 = alpha
    vbroadcastsd    %xmm1, %ymm1          # ymm1 = beta

    /* Compute stride = n * 8 (bytes per row) */
    movq    %rdi, %r11
    shlq    $3, %r11                      # r11 = stride

    /* Compute vector loop limit = n & ~3 */
    movq    %rdi, %r12
    andq    $-4, %r12                     # r12 = vec_limit

    /* Outer loop counter i (rbx) starts at 0 */
    xorq    %rbx, %rbx

.outer_loop:
    /* Zero vector accumulators for A and B */
    vxorpd  %ymm2, %ymm2, %ymm2           # accA
    vxorpd  %ymm3, %ymm3, %ymm3           # accB

    /* Inner vector loop index j (rax) starts at 0 */
    xorq    %rax, %rax

.vector_loop:
    cmpq    %r12, %rax
    jge     .end_vector_loop

    /* Load 4 doubles from x, A[i][j], B[i][j] */
    vmovupd (%r8,%rax,8), %ymm4           # x[j:j+4]
    vmovupd (%rsi,%rax,8), %ymm5          # A[i][j:j+4]
    vmovupd (%rdx,%rax,8), %ymm6          # B[i][j:j+4]

    /* accA += A * x */
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    /* accB += B * x */
    vmulpd  %ymm4, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm3, %ymm3

    addq    $4, %rax
    jmp     .vector_loop

.end_vector_loop:
    /* Horizontal sum of accA (ymm2) -> xmm2 */
    vextractf128 $1, %ymm2, %xmm4
    vaddpd       %xmm4, %xmm2, %xmm2
    vhaddpd      %xmm2, %xmm2, %xmm2

    /* Horizontal sum of accB (ymm3) -> xmm3 */
    vextractf128 $1, %ymm3, %xmm4
    vaddpd       %xmm4, %xmm3, %xmm3
    vhaddpd      %xmm3, %xmm3, %xmm3

    /* Scalar remainder loop for j = vec_limit .. n-1 */
.scalar_loop:
    cmpq    %rdi, %rax
    jge     .end_scalar_loop

    movsd   (%r8,%rax,8), %xmm4           # x[j]
    movsd   (%rsi,%rax,8), %xmm5          # A[i][j]
    movsd   (%rdx,%rax,8), %xmm6          # B[i][j]

    mulsd   %xmm4, %xmm5
    mulsd   %xmm4, %xmm6
    addsd   %xmm5, %xmm2                  # accA (low 64 bits of xmm2)
    addsd   %xmm6, %xmm3                  # accB (low 64 bits of xmm3)

    incq    %rax
    jmp     .scalar_loop

.end_scalar_loop:
    /* xmm2 = tmp[i], xmm3 = y_tmp */
    movsd   %xmm2, (%rcx)                 # store tmp[i]

    /* y[i] = alpha * tmp[i] + beta * y_tmp */
    vmulsd  %xmm0, %xmm2, %xmm4           # alpha * tmp[i]
    vmulsd  %xmm1, %xmm3, %xmm5           # beta * y_tmp
    vaddsd  %xmm5, %xmm4, %xmm4
    movsd   %xmm4, (%r9)                  # store y[i]

    /* Advance to next row */
    addq    %r11, %rsi                    # A += stride
    addq    %r11, %rdx                    # B += stride
    addq    $8, %rcx                      # tmp += 8
    addq    $8, %r9                       # y += 8

    incq    %rbx
    cmpq    %rdi, %rbx
    jl      .outer_loop

    /* Restore callee-saved registers and return */
    popq    %r12
    popq    %rbx
    ret

.size gesummv, .-gesummv
