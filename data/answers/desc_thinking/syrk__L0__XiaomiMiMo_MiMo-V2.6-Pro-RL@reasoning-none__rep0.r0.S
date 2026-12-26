.globl syrk
.text

# System V ABI Arguments:
# rdi: n
# rsi: m
# xmm0: alpha
# xmm1: beta
# rcx: C
# r8: A
# Note: 3rd and 4th integer/pointer args are skipped (rdx, r9)

syrk:
    # Prologue: Save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Adjust stack for alignment (Ensure RSP is 16-byte aligned)
    # Current RSP offset = 6 * 8 = 48 bytes. 48 % 16 = 8.
    # We need 8 bytes more padding (or subq $8).
    subq $8, %rsp

    # Save Matrix C pointer
    movq %rcx, %rbx       # rbx = C
    movq %rdi, %r12       # r12 = n
    movq %rsi, %r13       # r13 = m
    
    # Broadcast alpha and beta
    vbroadcastsd %xmm0, %ymm14  # ymm14 = alpha
    vbroadcastsd %xmm1, %ymm15  # ymm15 = beta

    # Initialize Row Index i = 0
    xorq %r14, %r14

.row_loop:
    cmpq %r12, %r14
    jge .done

    # Calculate Row Pointers
    movq %r14, %rax
    imulq %r13, %rax       # i * m
    leaq (%r8, %rax, 8), %r15 # r15 = &A[i] (Row A pointer)
    
    movq %r14, %rax
    imulq %r12, %rax       # i * n
    leaq (%rbx, %rax, 8), %rbp # rbp = &C[i] (Row C pointer)

    # Calculate row length (j <= i means length is i+1)
    leaq 1(%r14), %r9      # r9 = row_len

    # --- Phase 1: C *= beta ---
    xorq %rdx, %rdx        # rdx = j
    movq %rbp, %rax        # rax = Cptr

.beta_loop:
    addq $4, %rdx
    cmpq %r9, %rdx
    jg .beta_remainder     # If j > len, handle remainder
    
    # Process 4 Doubles
    vmovupd (%rax), %ymm0
    vmulpd %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%rax)
    addq $32, %rax
    jmp .beta_loop

.beta_remainder:
    subq $4, %rdx          # Revert jump
.beta_scalar:
    # Restore j1 efficiently
    cmpq %r9, %rdx
    jge .beta_done
    
    # Scalar Loop
    vmovsd (%rax), %xmm0
    vmulsd %xmm15, %xmm0, %xmm0
    vmovsd %xmm0, (%rax)
    addq $1, %rdx
    addq $8, %rax
    jmp .beta_scalar

.beta_done:
    # --- Phase 2: C += alpha * a * A_col ---
    xorq %r10, %r10        # k = 0
    
.k_loop:
    cmpq %r13, %r10
    jge .next_row
    
    # Load scalar and broadcast
    movq %r15, %rsi
    addq %r10, %rsi
    vmovss (%rsi), %xmm0
    vbroadcastss %xmm0, %ymm10  # ymm10 = a (float broadcast)
    
    # Multiply by alpha
    vcvtps2pd %ymm10, %ymm10    # Convert to double
    vmulpd %ymm14, %ymm10, %ymm10 # ymm10 = alpha * a
    
    # Calculate Column Pointer: A_col = &A[i] + k*m
    movq %r10, %rdx
    imulq %r13, %rdx
    leaq (%r8, %rdx, 8), %rsi   # rsi = &A[0][k]
    
    # Reset C pointers and column counter
    xorq %rdx, %rdx        # j = 0
    movq %rbp, %rax        # Cptr = &C[i]

.add_avx:
    addq $4, %rdx
    cmpq %r9, %rdx
    jg .add_remainder
    
    # Load A[j][k]
    vmovupd (%rsi), %ymm0
    vmulpd %ymm10, %ymm0, %ymm0 # a * A[j][k]
    
    # Load C and add
    vmovupd (%rax), %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rax)
    
    addq $32, %rsi
    addq $32, %rax
    jmp .add_avx

.add_remainder:
    subq $4, %rdx          # Revert jump
    # Handle scalar remainder
.add_scalar:
    cmpq %r9, %rdx
    jge .add_done
    
    vmovsd (%rsi), %xmm0
    vmulsd %xmm10, %xmm0, %xmm0
    vmovsd (%rax), %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%rax)
    
    addq $1, %rdx
    addq $8, %rsi
    addq $8, %rax
    jmp .add_scalar

.add_done:
    incq %r10
    jmp .k_loop

.next_row:
    incq %r14
    jmp .row_loop

.done:
    # Epilogue
    vzeroupper
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
