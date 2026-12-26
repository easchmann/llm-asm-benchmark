.section .text
.globl mvt
.type mvt, @function
mvt:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    # Arguments (System V AMD64):
    # rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
    movq    %rdi, %rbx            # rbx = n
    leaq    (,%rbx,8), %r11       # r11 = n * 8 (bytes per row)

    # ------------------------------------------------------------------
    # Kernel 1: x1 += A * y_1   (row-wise access)
    # ------------------------------------------------------------------
    movq    %r9, %r12             # r12 = row_ptr = A
    xorq    %r10, %r10            # r10 = i = 0

.p2align 4
kernel1_loop_i:
    cmpq    %rbx, %r10
    jge     kernel1_done

    vxorpd  %ymm0, %ymm0, %ymm0   # clear accumulator (ymm0)

    movq    %rbx, %r14
    andq    $-4, %r14             # r14 = n & ~3 (vector loop limit)
    xorq    %r13, %r13            # r13 = j = 0

.p2align 4
kernel1_vec_loop:
    cmpq    %r14, %r13
    jge     kernel1_hsum

    vmovupd (%rcx,%r13,8), %ymm1          # load y_1[j:j+4]
    vmovupd (%r12,%r13,8), %ymm2          # load A[row_ptr + j]
    vmulpd  %ymm2, %ymm1, %ymm1           # ymm1 = y_1 * A
    vaddpd  %ymm1, %ymm0, %ymm0           # accumulate

    addq    $4, %r13
    jmp     kernel1_vec_loop

kernel1_hsum:
    # Horizontal sum of ymm0 -> xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vmovhlps %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0           # xmm0 = sum of 4 elements

.p2align 4
kernel1_scalar_loop:
    cmpq    %rbx, %r13
    jge     kernel1_add_to_x1

    movsd   (%rcx,%r13,8), %xmm1          # y_1[j]
    vmulsd  (%r12,%r13,8), %xmm1, %xmm1   # * A[row_ptr + j]
    vaddsd  %xmm1, %xmm0, %xmm0           # accumulate

    addq    $1, %r13
    jmp     kernel1_scalar_loop

kernel1_add_to_x1:
    vaddsd  (%rsi,%r10,8), %xmm0, %xmm0   # x1[i] += sum
    movsd   %xmm0, (%rsi,%r10,8)          # store back

    addq    $1, %r10                      # i++
    addq    %r11, %r12                    # row_ptr += n*8
    jmp     kernel1_loop_i

kernel1_done:

    # ------------------------------------------------------------------
    # Kernel 2: x2 += A^T * y_2  (column-wise rewritten as row-wise DAXPY)
    # ------------------------------------------------------------------
    movq    %r9, %r12             # r12 = row_ptr = A
    xorq    %r10, %r10            # r10 = j = 0

.p2align 4
kernel2_loop_j:
    cmpq    %rbx, %r10
    jge     kernel2_done

    vbroadcastsd (%r8,%r10,8), %ymm0      # broadcast y_2[j] to all lanes

    movq    %rbx, %r14
    andq    $-4, %r14             # r14 = n & ~3
    xorq    %r13, %r13            # r13 = i = 0

.p2align 4
kernel2_vec_loop:
    cmpq    %r14, %r13
    jge     kernel2_scalar_loop

    vmovupd (%r12,%r13,8), %ymm1          # load A[row_ptr + i]
    vmulpd  %ymm0, %ymm1, %ymm1           # multiply by y_2[j]
    vmovupd (%rdx,%r13,8), %ymm2          # load x2[i]
    vaddpd  %ymm1, %ymm2, %ymm2           # x2 += ...
    vmovupd %ymm2, (%rdx,%r13,8)          # store x2[i]

    addq    $4, %r13
    jmp     kernel2_vec_loop

.p2align 4
kernel2_scalar_loop:
    cmpq    %rbx, %r13
    jge     kernel2_next_j

    movsd   (%r12,%r13,8), %xmm1          # A[row_ptr + i]
    vmulsd  %xmm0, %xmm1, %xmm1           # * y_2[j] (low lane of xmm0)
    vaddsd  (%rdx,%r13,8), %xmm1, %xmm1   # + x2[i]
    movsd   %xmm1, (%rdx,%r13,8)          # store

    addq    $1, %r13
    jmp     kernel2_scalar_loop

kernel2_next_j:
    addq    $1, %r10                      # j++
    addq    %r11, %r12                    # row_ptr += n*8
    jmp     kernel2_loop_j

kernel2_done:

    vzeroupper

    # Epilogue: restore callee-saved registers
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size mvt, .-mvt
