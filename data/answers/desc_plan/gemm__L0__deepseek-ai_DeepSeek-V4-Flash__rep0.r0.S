    .text
    .globl gemm
    .type gemm, @function

gemm:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Move arguments to callee-saved registers
    movq    %rdi, %rbx          # ni
    movq    %rsi, %r12          # nj
    movq    %rdx, %r13          # nk

    # Broadcast beta to ymm1 (for scaling loop)
    vbroadcastsd %xmm1, %ymm1

    # Prepare row pointers
    # r14 = C, r15 = A
    movq    %rcx, %r14          # C row pointer (current)
    movq    %r8, %r15           # A row pointer (current)

    # Loop over i
    xorq    %r10, %r10          # i = 0
.Li_loop:
    cmpq    %rbx, %r10
    jge     .Lend_i

    # Compute nj*8 stride
    imulq   $8, %r12, %r9       # r9 = nj*8
  
    # ---- Beta scaling loop ----
    # Compute number of full AVX vectors: nj / 4
    movq    %r12, %rax
    sarq    $2, %rax            # rax = nj / 4
    movq    %rax, %r8           # r8 = full vector count
    # Compute remainder: nj % 4
    movq    %r12, %rcx
    andq    $3, %rcx            # rcx = remainder

    # Pointer for C row
    movq    %r14, %r11          # r11 = current C pointer for scaling

    # Process full AVX vectors (4 doubles each)
    xorq    %rdx, %rdx          # vector index = 0
.Lbeta_vec_loop:
    cmpq    %r8, %rdx
    jge     .Lbeta_vec_done

    vmovupd (%r11), %ymm0
    vmulpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r11)

    addq    $32, %r11
    incq    %rdx
    jmp     .Lbeta_vec_loop

.Lbeta_vec_done:
    # Handle remainder (scalar)
    xorq    %rdx, %rdx          # remainder index
.Lbeta_rem_loop:
    cmpq    %rcx, %rdx
    jge     .Lbeta_rem_done

    movsd   (%r11), %xmm0
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, (%r11)

    addq    $8, %r11
    incq    %rdx
    jmp     .Lbeta_rem_loop

.Lbeta_rem_done:

    # ---- K loop ----
    xorq    %r11, %r11          # k = 0
.Lk_loop:
    cmpq    %r13, %r11
    jge     .Lend_k

    # Load A[i*nk + k] = *(r15 + k*8)
    movsd   (%r15,%r11,8), %xmm0
    # Multiply by alpha: xmm0 = alpha * A value
    vmulsd  %xmm0, %xmm0, %xmm0  # Note: xmm0 contains alpha from calling convention
    # Broadcast to ymm2
    vbroadcastsd %xmm0, %ymm2

    # Compute B row pointer: B + k*nj*8
    movq    %r9, %rax           # nj*8
    imulq   %r11, %rax          # k*nj*8
    leaq    (%r9,%rax), %rsi    # B + k*nj*8 (but we need base B)
    # Actually use base B from saved original? Need to get B pointer.
    # We'll use callee-saved r14 as C, but we need B pointer. Let's use stack or recalc.
    # For now, compute B row from base B that we stashed earlier.
    # We didn't save B; let's restore it from original argument position.
    # Note: we clobbered r8/r9. We'll fetch B from stack.
    # Instead, let's keep B base in a register we haven't used.

    # Re-fetch B from stack (original 9th argument = B at 8(%rsp) after prologue pushes?)
    # Actually we've pushed 5 regs, so original r9 = B is now at 40(%rsp).
    # Let's simplify: we'll load B base from original location.
    movq    40(%rsp), %rsi      # B base pointer

    # Compute B row pointer: B + k*nj*8
    movq    %r9, %rax
    imulq   %r11, %rax
    addq    %rax, %rsi          # rsi = B + k*nj*8

    # Compute C row pointer (current, we have r14)
    movq    %r14, %rcx          # rcx = C row (start of row)

    # Inner j loop (vector + scalar)
    # Full AVX vectors: nj/4
    movq    %r12, %rax
    sarq    $2, %rax
    movq    %rax, %rdx          # rdx = full vector count
    # Remainder
    movq    %r12, %rcx
    andq    $3, %rcx            # rcx = remainder

    # Vector loop over j
    xorq    %r8, %r8            # vector index
.Linner_vec_loop:
    cmpq    %rdx, %r8
    jge     .Linner_vec_done

    vmovupd (%rsi), %ymm3       # B vector
    vmovupd (%rcx), %ymm4       # C vector
    vfmadd231pd %ymm2, %ymm3, %ymm4   # C = C + a_scaled * B
    vmovupd %ymm4, (%rcx)

    addq    $32, %rsi
    addq    $32, %rcx
    incq    %r8
    jmp     .Linner_vec_loop

.Linner_vec_done:
    # Scalar remainder
    xorq    %r8, %r8            # remainder index
.Linner_rem_loop:
    cmpq    %rcx, %r8
    jge     .Linner_rem_done

    movsd   (%rsi), %xmm3
    movsd   (%rcx), %xmm4
    vfmadd231sd %xmm2, %xmm3, %xmm4   # C = C + a_scaled * B (scalar)
    movsd   %xmm4, (%rcx)

    addq    $8, %rsi
    addq    $8, %rcx
    incq    %r8
    jmp     .Linner_rem_loop

.Linner_rem_done:

    # Advance k
    incq    %r11
    jmp     .Lk_loop

.Lend_k:
    # Advance i: move to next C row (add nj*8) and A row (add nk*8)
    addq    %r9, %r14           # C += nj*8
    imulq   $8, %r13, %rax
    addq    %rax, %r15          # A += nk*8

    incq    %r10
    jmp     .Li_loop

.Lend_i:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size gemm, .-gemm
