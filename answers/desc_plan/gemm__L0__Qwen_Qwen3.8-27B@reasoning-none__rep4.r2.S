.globl gemm
.text
.p2align 4

/*
 * void gemm(long ni, long nj, long nk, double alpha, double beta,
 *           double *C, const double *A, const double *B)
 *
 * System V AMD64 ABI:
 *   rdi = ni
 *   rsi = nj
 *   rdx = nk
 *   xmm0 = alpha
 *   xmm1 = beta
 *   rcx = C
 *   r8  = A
 *   r9  = B
 */

gemm:
    # Save callee-saved registers
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %r16
    push %r17

    # Map arguments to callee-saved/working registers
    mov %rdi, %r14          # r14 = ni
    mov %rsi, %r15          # r15 = nj
    mov %rdx, %r10          # r10 = nk
    mov %rcx, %r13          # r13 = C
    mov %r8,  %r12          # r12 = A
    mov %r9,  %rbx          # rbx  = B

    # Broadcast alpha and beta to full YMM registers
    vbroadcastsd %xmm0, %ymm16   # ymm16 = alpha broadcast
    vbroadcastsd %xmm1, %ymm17   # ymm17 = beta broadcast

    # Precompute nj * 8 (byte stride for rows of C and B)
    mov %r15, %r11
    shl $3, %r11              # r11 = nj * 8

    # i loop: i from 0 to ni-1
    xor %r16, %r16            # r16 = i

.i_loop:
    cmp %r14, %r16
    jge .done

    # Compute A_row = A + i * nk * 8
    mov %r16, %r17
    imul %r10, %r17           # r17 = i * nk
    shl $3, %r17              # r17 = i * nk * 8
    lea (%r12,%r17), %r17     # r17 = A_row pointer

    # Compute C_row = C + i * nj * 8
    mov %r16, %r11
    imul %r15, %r11           # r11 = i * nj
    shl $3, %r11              # r11 = i * nj * 8
    lea (%r13,%r11), %r11     # r11 = C_row pointer

    # Scale C row by beta
    xor %rcx, %rcx            # rcx = j

.scale_vec_loop:
    # Check if we can process 4 more elements
    add $4, %rcx
    cmp %r15, %rcx
    jg .scale_scalar

    # Process 4 elements
    mov %rcx, %r12
    sub $4, %r12              # r12 = j (current)
    shl $3, %r12              # r12 = j * 8
    lea (%r11,%r12), %r12     # r12 = C_row + j*8

    vmovapd (%r12), %ymm0
    vmulpd %ymm17, %ymm0, %ymm0
    vmovapd %ymm0, (%r12)

    sub $4, %rcx              # undo the increment, we'll add 4 below
    add $4, %rcx              # rcx = j + 4
    jmp .scale_vec_loop

.scale_scalar:
    # rcx is one past the last vector element, so j = rcx - 4 + remainder
    # Actually, let's just use rcx as the current j position
    # After the vector loop, rcx points to the next unprocessed element
    # But we incremented rcx by 4 before checking, so if we exited,
    # rcx > nj, and the last valid vector start was rcx - 4
    # So scalar starts at rcx - 4? No, that's not right.
    # Let me re-think: in the vector loop, we check j+4 <= nj.
    # If j+4 > nj, we exit. So j is the last unprocessed index.
    # But we modified rcx. Let me fix the logic.

    # Reset: rcx should be the starting index for scalar part
    # The vector loop processed indices 0, 4, 8, ..., up to but not including
    # the first j where j+4 > nj. So the scalar part starts at that j.
    # Let's just compute it cleanly.

    mov %r15, %rcx            # rcx = nj
    and $-4, %rcx             # rcx = largest multiple of 4 <= nj
    # rcx is now the start of the scalar part

    cmp %r15, %rcx
    jge .k_loop_start

    # Process scalar elements
.scale_scalar_loop:
    mov %rcx, %r12
    shl $3, %r12
    lea (%r11,%r12), %r12     # r12 = C_row + j*8

    vmovsd (%r12), %xmm0
    vmulsd %xmm17, %xmm0, %xmm0
    vmovsd %xmm0, (%r12)

    add $1, %rcx
    cmp %r15, %rcx
    jl .scale_scalar_loop

.k_loop_start:
    xor %rdx, %rdx            # rdx = k

.k_loop:
    cmp %r10, %rdx
    jge .next_i

    # Load A[i][k]
    mov %rdx, %r12
    shl $3, %r12
    lea (%r17,%r12), %r12     # r12 = A_row + k*8

    vmovsd (%r12), %xmm0
    vbroadcastsd %xmm0, %ymm0  # ymm0 = A_val broadcast

    # j loop for this k
    xor %rcx, %rcx            # rcx = j

.k_vec_loop:
    # Check if we can process 4 more elements
    add $4, %rcx
    cmp %r15, %rcx
    jg .k_scalar

    # Process 4 elements
    mov %rcx, %r12
    sub $4, %r12              # r12 = j (current)
    shl $3, %r12              # r12 = j * 8

    # B address: B + k * nj * 8 + j * 8
    mov %rdx, %rax
    imul %r15, %rax           # rax = k * nj
    shl $3, %rax              # rax = k * nj * 8
    lea (%rbx,%rax,%r12), %rax  # rax = B + k*nj*8 + j*8

    vmovapd (%rax), %ymm1     # ymm1 = B_vec
    vmulpd %ymm0, %ymm1, %ymm1  # ymm1 = A_val * B_vec
    vmulpd %ymm16, %ymm1, %ymm1 # ymm1 = alpha * A_val * B_vec

    # C address: C_row + j * 8
    lea (%r11,%r12), %r12     # r12 = C_row + j*8

    vmovapd (%r12), %ymm2
    vaddpd %ymm1, %ymm2, %ymm2
    vmovapd %ymm2, (%r12)

    sub $4, %rcx              # undo the increment
    add $4, %rcx              # rcx = j + 4
    jmp .k_vec_loop

.k_scalar:
    # Compute start of scalar part
    mov %r15, %rcx            # rcx = nj
    and $-4, %rcx             # rcx = start of scalar part

    cmp %r15, %rcx
    jge .k_next_k

.k_scalar_loop:
    mov %rcx, %r12
    shl $3, %r12

    # B address
    mov %rdx, %rax
    imul %r15, %rax
    shl $3, %rax
    lea (%rbx,%rax,%r12), %rax

    vmovsd (%rax), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1      # A_val * B_val
    vmulsd %xmm16, %xmm1, %xmm1     # * alpha

    # C address
    lea (%r11,%r12), %r12

    vmovsd (%r12), %xmm2
    vaddsd %xmm1, %xmm2, %xmm2
    vmovsd %xmm2, (%r12)

    add $1, %rcx
    cmp %r15, %rcx
    jl .k_scalar_loop

.k_next_k:
    add $1, %rdx
    jmp .k_loop

.next_i:
    add $1, %r16              # i++
    jmp .i_loop

.done:
    pop %r17
    pop %r16
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
