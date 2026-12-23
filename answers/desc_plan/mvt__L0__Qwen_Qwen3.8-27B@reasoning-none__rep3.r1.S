# x86-64 System V ABI
# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)

.text
.globl mvt

mvt:
    # Arguments:
    # %rdi = n
    # %rsi = x1
    # %rdx = x2
    # %rcx = y_1
    # %r8  = y_2
    # %r9  = A

    # Save callee-saved registers we will use
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # Register allocation:
    # %rax = n
    # %rbx = x1 base
    # %rcx = x2 base
    # %rdx = y_1 base
    # %rdi = y_2 base
    # %r8  = A base
    # %r9  = i (outer loop index)
    # %r10 = j (inner loop index / temp)
    # %r11 = temp (row pointer / temp)
    # %r12 = vector limit (n - n%4)
    # %r13 = temp
    # %r14 = temp
    # %r15 = temp

    mov %rdi, %rax      # rax = n
    mov %rsi, %rbx      # rbx = x1
    mov %rdx, %rcx      # rcx = x2
    mov %rcx, %rdx      # rdx = y_1 (original rcx argument)
    mov %r8,  %rdi      # rdi = y_2
    mov %r9, %r8        # r8 = A

    # If n == 0, just return (though problem says n >= 1)
    test %rax, %rax
    jz .L_done

    # ========== LOOP 1: x1[i] += sum_j A[i*n+j] * y_1[j] ==========
    xor %r9, %r9        # i = 0

.L1_outer:
    # r9 = i
    # Compute A + i * n * 8
    mov %rax, %r10
    imul %r9, %r10      # r10 = i * n
    lea (%r8, %r10, 8), %r11   # r11 = A + i*n*8

    # Initialize accumulators
    vxorpd %ymm0, %ymm0, %ymm0   # ymm0 = vector accumulator (4 doubles)
    vxorpd %xmm1, %xmm1, %xmm1   # xmm1 = scalar accumulator

    # Compute vector limit: n & ~3
    mov %rax, %r12
    and $-4, %r12       # r12 = n - (n % 4)

    # Vector inner loop
    xor %r10, %r10      # j = 0

.L1_vec:
    cmp %r12, %r10
    jge .L1_scalar

    # Load y_1[j..j+3] into ymm2
    # Address: rdx + j*8
    vmovupd (%rdx, %r10, 8), %ymm2

    # Load A[i*n + j..j+3] into ymm3
    # Address: r11 + j*8
    vmovupd (%r11, %r10, 8), %ymm3

    # Multiply and accumulate
    vmulpd %ymm2, %ymm3, %ymm3
    vaddpd %ymm3, %ymm0, %ymm0

    add $4, %r10
    jmp .L1_vec

.L1_scalar:
    cmp %rax, %r10
    jge .L1_finish

    # Load y_1[j] into xmm2
    vmovsd (%rdx, %r10, 8), %xmm2

    # Load A[i*n + j] into xmm3
    vmovsd (%r11, %r10, 8), %xmm3

    # Multiply and add to scalar accumulator
    vmulpd %xmm2, %xmm3, %xmm3
    vaddsd %xmm3, %xmm1, %xmm1

    add $1, %r10
    jmp .L1_scalar

.L1_finish:
    # Sum the 4 elements of ymm0 into a single double in xmm0
    # ymm0 = [a0, a1, a2, a3]
    vmovdqu %xmm0, %xmm4       # xmm4 = [a0, a1, ?, ?] (lower half)
    vextractf128 $1, %ymm0, %xmm5  # xmm5 = [a2, a3, ?, ?] (upper half)
    vaddpd %xmm4, %xmm5, %xmm4     # xmm4 = [a0+a2, a1+a3, ?, ?]
    vshufpd $5, %xmm4, %xmm4       # xmm4 = [a1+a3, a0+a2, a1+a3, a0+a2]
    vaddpd %xmm4, %xmm5, %xmm5     # This is wrong, let me redo

    # Let me redo the horizontal sum properly:
    # ymm0 = [a0, a1, a2, a3]
    # Step 1: xmm_low = [a0, a1, 0, 0], xmm_high = [a2, a3, 0, 0]
    # Step 2: xmm_temp = [a0+a2, a1+a3, 0, 0]
    # Step 3: shuffle xmm_temp to get [a1+a3, a0+a2, 0, 0]
    # Step 4: add: [a0+a1+a2+a3, ?, ?, ?]

    vmovdqu %xmm0, %xmm4       # xmm4 = [a0, a1, 0, 0]
    vextractf128 $1, %ymm0, %xmm5  # xmm5 = [a2, a3, 0, 0]
    vaddpd %xmm4, %xmm5, %xmm4     # xmm4 = [a0+a2, a1+a3, 0, 0]
    vshufpd $5, %xmm4, %xmm4       # xmm4 = [a1+a3, a0+a2, a1+a3, a0+a2]
    # Now we need to add the low double of the original shuffled... 
    # Actually, let's do it differently:
    # After vaddpd, xmm4 = [a0+a2, a1+a3, 0, 0]
    # We want to sum these two: (a0+a2) + (a1+a3)
    # Use vshufpd to swap the two doubles in the lower 128 bits
    vshufpd $5, %xmm4, %xmm4       # xmm4 = [a1+a3, a0+a2, a1+a3, a0+a2]
    # Now the low double is a1+a3, and we had a0+a2 in the low double before shuffle
    # Wait, this is getting confused. Let me use a cleaner approach:

    # Clean horizontal sum of ymm0:
    # 1. Move low 128 bits to xmm4
    # 2. Extract high 128 bits to xmm5
    # 3. Add them element-wise: [a0+a2, a1+a3, 0, 0]
    # 4. Shuffle to swap the two lower doubles: [a1+a3, a0+a2, 0, 0]
    # 5. Add the low double of step 3 result with the low double of step 4 result

    # Let me just do:
    vmovdqu %xmm0, %xmm4       # [a0, a1, 0, 0]
    vextractf128 $1, %ymm0, %xmm5  # [a2, a3, 0, 0]
    vaddpd %xmm4, %xmm5, %xmm4     # [a0+a2, a1+a3, 0, 0]
    # Now sum the two doubles in xmm4
    vshufpd $5, %xmm4, %xmm5       # xmm5 = [a1+a3, a0+a2, a1+a3, a0+a2]
    vaddpd %xmm4, %xmm5, %xmm4     # xmm4 = [(a0+a2)+(a1+a3), (a1+a3)+(a0+a2), 0, 0]
    # Low double of xmm4 is now a0+a1+a2+a3

    # Add scalar remainder
    vaddsd %xmm1, %xmm4, %xmm4

    # Add to x1[i] and store
    lea (%rbx, %r9, 8), %r13
    vmovsd (%r13), %xmm6
    vaddsd %xmm6, %xmm4, %xmm4
    vmovsd %xmm4, (%r13)

    add $1, %r9
    cmp %rax, %r9
    jl .L1_outer

    # ========== LOOP 2: x2[i] += sum_j A[j*n+i] * y_2[j] ==========
    xor %r9, %r9        # i = 0

.L2_outer:
    # r9 = i
    vxorpd %xmm0, %xmm0, %xmm0   # scalar accumulator
    xor %r10, %r10      # j = 0

.L2_inner:
    cmp %rax, %r10
    jge .L2_finish

    # Compute A[j*n + i]
    mov %rax, %r11
    imul %r10, %r11     # r11 = j * n
    add %r9, %r11       # r11 = j*n + i
    lea (%r8, %r11, 8), %r13   # address of A[j*n + i]

    # Load A[j*n + i] and y2[j]
    vmovsd (%r13), %xmm1
    vmovsd (%rdi, %r10, 8), %xmm2

    # Multiply and accumulate
    vmulpd %xmm1, %xmm2, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0

    add $1, %r10
    jmp .L2_inner

.L2_finish:
    # Add to x2[i] and store
    lea (%rcx, %r9, 8), %r13
    vmovsd (%r13), %xmm3
    vaddsd %xmm3, %xmm0, %xmm0
    vmovsd %xmm0, (%r13)

    add $1, %r9
    cmp %rax, %r9
    jl .L2_outer

.L_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

    .section .note.GNU-stack,"",@progbits
