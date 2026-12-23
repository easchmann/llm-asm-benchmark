.globl syrk
.text

# System V ABI Arguments:
# rdi: n
# rsi: m
# xmm0: alpha
# xmm1: beta
# rcx: C
# r8: A

syrk:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp   # Stack alignment (48 + 8 = 56)

    # Save arguments
    movq %rcx, %rbx         # rbx = C pointer
    movq %rdi, %r12         # r12 = n
    movq %rsi, %r13         # r13 = m
    movq %r8,  %r15         # r15 = A pointer
    
    # Broadcast scalars to YMM registers (doubles)
    vbroadcastsd %xmm0, %ymm14  # ymm14 = alpha
    vbroadcastsd %xmm1, %ymm15  # ymm15 = beta

    xorq %r14, %r14         # i = 0

.row_loop:
    cmpq %r12, %r14
    jge .done

    # Row pointers
    # C row base: rbx + i * n * 8
    movq %r14, %rax
    imulq %r12, %rax
    leaq (%rbx, %rax, 8), %rbp  # rbp = &C[i][0]
    
    # A row base: r15 + i * m * 8
    movq %r14, %rax
    imulq %r13, %rax
    leaq (%r15, %rax, 8), %r8   # r8 = &A[i][0] (derived; original r8 saved in r15)

    # Row length for j (0 <= j <= i) is i + 1
    leaq 1(%r14), %r9       # r9 = row_len
    
    # --- Phase 1: C *= beta ---
    xorq %rdx, %rdx         # j = 0
    movq %rbp, %rax         # curr ptr

.beta_loop:
    addq $4, %rdx
    cmpq %r9, %rdx
    jg .beta_remainder

    vmovupd (%rax), %ymm0
    vmulpd %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%rax)
    addq $32, %rax
    jmp .beta_loop

.beta_remainder:
    subq $4, %rdx
    
.beta_scalar:
    cmpq %r9, %rdx
    jge .beta_done
    
    vmovsd (%rax), %xmm0
    vmulsd %xmm15, %xmm0, %xmm0
    vmovsd %xmm0, (%rax)
    
    incq %rdx
    addq $8, %rax
    jmp .beta_scalar

.beta_done:
    # --- Phase 2: C += alpha * A[i][k] * A[:, k] ---
    xorq %r10, %r10         # k = 0
    
.k_loop:
    cmpq %r13, %r10
    jge .next_row
    
    # Load scalar A[i][k]
    movq %r10, %rax
    leaq (%r8, %rax, 8), %rsi   # &A[i][k]
    vmovsd (%rsi), %xmm0
    vbroadcastsd %xmm0, %ymm10  # ymm10 = A[i][k]
    
    # Multiply by alpha
    vmulpd %ymm14, %ymm10, %ymm10 # ymm10 = alpha * A[i][k]

    # Column k base of A: A pointer + k*8
    movq %r15, %rsi
    leaq (%rsi, %r10, 8), %rsi
    
    # Reset row accumulators
    xorq %rdx, %rdx         # j = 0
    movq %rbp, %rax         # Cptr = &C[i][0]

.add_avx:
    addq $4, %rdx
    cmpq %r9, %rdx
    jg .add_remainder
    
    # Load 4 doubles of C
    vmovupd (%rax), %ymm0
    
    # Load 4 doubles of A column strided, then add
    # Note: A is row major, so we stride by m*8 bytes
    leaq (%rsi, %r13, 8), %rdi # &A[j+1][k]
    addq %r13, %rdi
    addq %r13, %rdi
    addq %r13, %rdi
    # rsi points to A[j][k], rdi trick not needed if we just load scalar and vectorize mul.
    # For simplicity and performance without gather (AVX2 Gather is slow/complex), scalarize the load:
    # Since loading 4 strided doubles for A is expensive, typically SYRK vectorizes over row (C) contiguous.
    # However, A contiguous row indexing for k_loop vectorization is different.
    # Here we do scalar math for A to keep code simple and correct.
    
    # Actually, since we have to write valid & performant code without AVX-512 or Gather:
    # Scalar load of A, broadcast, vector mul-add on C.

    # Load A[j][k]
    vmovsd (%rsi), %xmm1        # A[j][k]
    vbroadcastsd %xmm1, %ymm1   # ymm1 = A[j][k]
    
    vmulpd %ymm10, %ymm1, %ymm1 # alpha * A[i][k] * A[j][k]
    vaddpd %ymm0, %ymm1, %ymm0  # C + ...
    
    vmovupd %ymm0, (%rax)
    
    # Since we only vectorized C loads but effectively did scalar A, update pointers:
    addq $32, %rax
    # Update rsi (A column pointer) by 32 bytes? NO! Stride is m.
    # We need scalar stepping for A.
    
    # Let's strictly follow the loop bounds:
    # We counter-incremented rdx by 4, so we need to increment rsi by 4 * m * 8
    leaq (%r13, %r13, 2), %rdi # 3 * m
    addq %r13, %rdi              # 4 * m
    leaq (%rsi, %rdi, 8), %rsi
    
    jmp .add_avx

.add_remainder:
    subq $4, %rdx
    
.add_scalar:
    cmpq %r9, %rdx
    jge .add_done
    
    vmovsd (%rsi), %xmm1
    vmovsd (%rax), %xmm0
    vmulsd %xmm10, %xmm1, %xmm1 # Note: xmm10 is lower 64 bits of ymm10
    vaddsd %xmm0, %xmm1, %xmm0
    vmovsd %xmm0, (%rax)
    
    incq %rdx
    addq $8, %rax
    leaq (%rsi, %r13, 8), %rsi  # Advance A column pointer by m*8
    
    jmp .add_scalar

.add_done:
    incq %r10
    jmp .k_loop

.next_row:
    incq %r14
    jmp .row_loop

.done:
    vzeroupper
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
