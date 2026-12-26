    .text
    .globl heat3d
    .type heat3d, @function

heat3d:
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Arguments:
    # rdi = tsteps
    # rsi = n
    # rdx = A
    # rcx = B

    movq %rsi, %r12          # r12 = n
    movq %rdx, %r13          # r13 = A base
    movq %rcx, %r14          # r14 = B base

    # Compute n2 = n*n
    movq %r12, %rax
    imulq %r12, %rax
    movq %rax, %rbp          # rbp = n^2

    # n3 = n*n*n (not used but for completeness)
    # movq %rbp, %rax
    # imulq %r12, %rax

    # Stride constants
    movq %rbp, %r10          # r10 = n^2  (stride for k-direction)
    movq %r12, %r11          # r11 = n    (stride for j-direction)

    # Main time step loop
    movq %rdi, %rbx          # rbx = tsteps

.Ltstep_loop:
    testq %rbx, %rbx
    jz .Ldone

    # --- Step from A to B ---
    # For i from 1 to n-2
    movq $1, %r8             # i
    leaq -2(%r12), %r15      # n-2 for bounds check

.Li_loop_A_to_B:
    cmpq %r15, %r8
    jg .Lstep_B

    # For j from 1 to n-2
    movq $1, %r9             # j
.Lj_loop_A_to_B:
    cmpq %r15, %r9
    jg .Lnext_i_A_B

    # For k from 1 to n-2, vectorized by 4
    movq $1, %rcx            # k
.Lk_loop_A_to_B:
    leaq -2(%r12), %rdx
    cmpq %rdx, %rcx
    jg .Lnext_j_A_B

    # Ensure we don't go out of bounds on the vector load (k+3 <= n-2)
    # We'll check before the vector block and handle tail scalar if needed later.
    # For simplicity, we process 4 at a time but only if k+3 <= n-2, otherwise break.
    leaq -5(%r12), %rdx     # n-5
    cmpq %rdx, %rcx
    jg .Lscalar_k_A_B       # tail handle

    # Compute base index for (i, j, k)
    # idx = (i*n + j)*n + k, then *8
    movq %r8, %rax
    imulq %r12, %rax
    addq %r9, %rax
    imulq %r12, %rax
    addq %rcx, %rax
    shlq $3, %rax
    movq %rax, %rsi

    # Load A[center], west, east, south, north, bottom, top
    vmovupd (%r13,%rsi), %ymm0          # center
    vmovupd -8(%r13,%rsi), %ymm1        # west (k-1)
    vmovupd 8(%r13,%rsi), %ymm2         # east (k+1)
    movq %rsi, %rdi
    subq %r11, %rdi                     # south (i,j-1,k)
    vmovupd (%r13,%rdi), %ymm3
    movq %rsi, %rdx
    addq %r11, %rdx                     # north (i,j+1,k)
    vmovupd (%r13,%rdx), %ymm4
    movq %rsi, %rcx
    subq %r10, %rcx                     # bottom (i-1,j,k)
    vmovupd (%r13,%rcx), %ymm5
    movq %rsi, %r8
    addq %r10, %r8                      # top (i+1,j,k)
    vmovupd (%r13,%r8), %ymm6

    # Compute D_i = east - 2*center + west
    vaddpd %ymm1, %ymm2, %ymm7
    vsubpd %ymm0, %ymm7, %ymm7
    vsubpd %ymm0, %ymm7, %ymm7          # D_i

    # D_j = north - 2*center + south
    vaddpd %ymm3, %ymm4, %ymm8
    vsubpd %ymm0, %ymm8, %ymm8
    vsubpd %ymm0, %ymm8, %ymm8          # D_j

    # D_k = top - 2*center + bottom
    vaddpd %ymm5, %ymm6, %ymm9
    vsubpd %ymm0, %ymm9, %ymm9
    vsubpd %ymm0, %ymm9, %ymm9          # D_k

    # Sum and scale
    vaddpd %ymm7, %ymm8, %ymm10
    vaddpd %ymm9, %ymm10, %ymm10
    vmulpd .Lone_eighth(%rip), %ymm10, %ymm10
    vaddpd %ymm0, %ymm10, %ymm10        # B = A + 0.125*(D_i+D_j+D_k)

    # Store to B
    vmovupd %ymm10, (%r14,%rsi)

    # Advance k by 4 and continue vector loop
    addq $4, %rcx
    jmp .Lk_loop_A_to_B

.Lscalar_k_A_B:
    # Handle remaining 1-3 elements scalar
.Lscalar_loop_A_B:
    leaq -2(%r12), %rdx
    cmpq %rdx, %rcx
    jg .Lnext_j_A_B

    # Compute index
    movq %r8, %rax
    imulq %r12, %rax
    addq %r9, %rax
    imulq %r12, %rax
    addq %rcx, %rax
    shlq $3, %rax
    movq %rax, %rsi

    # Load scalars
    vmovsd (%r13,%rsi), %xmm0
    vmovsd -8(%r13,%rsi), %xmm1
    vmovsd 8(%r13,%rsi), %xmm2
    movq %rsi, %rdi
    subq %r11, %rdi
    vmovsd (%r13,%rdi), %xmm3
    movq %rsi, %rdx
    addq %r11, %rdx
    vmovsd (%r13,%rdx), %xmm4
    movq %rsi, %rcx
    subq %r10, %rcx
    vmovsd (%r13,%rcx), %xmm5
    movq %rsi, %r8
    addq %r10, %r8
    vmovsd (%r13,%r8), %xmm6

    vaddsd %xmm1, %xmm2, %xmm7
    vsubsd %xmm0, %xmm7, %xmm7
    vsubsd %xmm0, %xmm7, %xmm7

    vaddsd %xmm3, %xmm4, %xmm8
    vsubsd %xmm0, %xmm8, %xmm8
    vsubsd %xmm0, %xmm8, %xmm8

    vaddsd %xmm5, %xmm6, %xmm9
    vsubsd %xmm0, %xmm9, %xmm9
    vsubsd %xmm0, %xmm9, %xmm9

    vaddsd %xmm7, %xmm8, %xmm10
    vaddsd %xmm9, %xmm10, %xmm10
    vmulsd .Lone_eighth_sd(%rip), %xmm10, %xmm10
    vaddsd %xmm0, %xmm10, %xmm10
    vmovsd %xmm10, (%r14,%rsi)

    incq %rcx
    jmp .Lscalar_loop_A_B

.Lnext_j_A_B:
    incq %r9
    jmp .Lj_loop_A_to_B

.Lnext_i_A_B:
    incq %r8
    jmp .Li_loop_A_to_B

.Lstep_B:
    # --- Step from B to A ---
    movq $1, %r8
.Li_loop_B_to_A:
    cmpq %r15, %r8
    jg .Ldone_step

    movq $1, %r9
.Lj_loop_B_to_A:
    cmpq %r15, %r9
    jg .Lnext_i_B_A

    movq $1, %rcx
.Lk_loop_B_to_A:
    leaq -2(%r12), %rdx
    cmpq %rdx, %rcx
    jg .Lnext_j_B_A

    leaq -5(%r12), %rdx
    cmpq %rdx, %rcx
    jg .Lscalar_k_B_A

    movq %r8, %rax
    imulq %r12, %rax
    addq %r9, %rax
    imulq %r12, %rax
    addq %rcx, %rax
    shlq $3, %rax
    movq %rax, %rsi

    vmovupd (%r14,%rsi), %ymm0
    vmovupd -8(%r14,%rsi), %ymm1
    vmovupd 8(%r14,%rsi), %ymm2
    movq %rsi, %rdi
    subq %r11, %rdi
    vmovupd (%r14,%rdi), %ymm3
    movq %rsi, %rdx
    addq %r11, %rdx
    vmovupd (%r14,%rdx), %ymm4
    movq %rsi, %rcx
    subq %r10, %rcx
    vmovupd (%r14,%rcx), %ymm5
    movq %rsi, %r8
    addq %r10, %r8
    vmovupd (%r14,%r8), %ymm6

    vaddpd %ymm1, %ymm2, %ymm7
    vsubpd %ymm0, %ymm7, %ymm7
    vsubpd %ymm0, %ymm7, %ymm7

    vaddpd %ymm3, %ymm4, %ymm8
    vsubpd %ymm0, %ymm8, %ymm8
    vsubpd %ymm0, %ymm8, %ymm8

    vaddpd %ymm5, %ymm6, %ymm9
    vsubpd %ymm0, %ymm9, %ymm9
    vsubpd %ymm0, %ymm9, %ymm9

    vaddpd %ymm7, %ymm8, %ymm10
    vaddpd %ymm9, %ymm10, %ymm10
    vmulpd .Lone_eighth(%rip), %ymm10, %ymm10
    vaddpd %ymm0, %ymm10, %ymm10
    vmovupd %ymm10, (%r13,%rsi)

    addq $4, %rcx
    jmp .Lk_loop_B_to_A

.Lscalar_k_B_A:
.Lscalar_loop_B_A:
    leaq -2(%r12), %rdx
    cmpq %rdx, %rcx
    jg .Lnext_j_B_A

    movq %r8, %rax
    imulq %r12, %rax
    addq %r9, %rax
    imulq %r12, %rax
    addq %rcx, %rax
    shlq $3, %rax
    movq %rax, %rsi

    vmovsd (%r14,%rsi), %xmm0
    vmovsd -8(%r14,%rsi), %xmm1
    vmovsd 8(%r14,%rsi), %xmm2
    movq %rsi, %rdi
    subq %r11, %rdi
    vmovsd (%r14,%rdi), %xmm3
    movq %rsi, %rdx
    addq %r11, %rdx
    vmovsd (%r14,%rdx), %xmm4
    movq %rsi, %rcx
    subq %r10, %rcx
    vmovsd (%r14,%rcx), %xmm5
    movq %rsi, %r8
    addq %r10, %r8
    vmovsd (%r14,%r8), %xmm6

    vaddsd %xmm1, %xmm2, %xmm7
    vsubsd %xmm0, %xmm7, %xmm7
    vsubsd %xmm0, %xmm7, %xmm7

    vaddsd %xmm3, %xmm4, %xmm8
    vsubsd %xmm0, %xmm8, %xmm8
    vsubsd %xmm0, %xmm8, %xmm8

    vaddsd %xmm5, %xmm6, %xmm9
    vsubsd %xmm0, %xmm9, %xmm9
    vsubsd %xmm0, %xmm9, %xmm9

    vaddsd %xmm7, %xmm8, %xmm10
    vaddsd %xmm9, %xmm10, %xmm10
    vmulsd .Lone_eighth_sd(%rip), %xmm10, %xmm10
    vaddsd %xmm0, %xmm10, %xmm10
    vmovsd %xmm10, (%r13,%rsi)

    incq %rcx
    jmp .Lscalar_loop_B_A

.Lnext_j_B_A:
    incq %r9
    jmp .Lj_loop_B_to_A

.Lnext_i_B_A:
    incq %r8
    jmp .Li_loop_B_to_A

.Ldone_step:
    decq %rbx
    jmp .Ltstep_loop

.Ldone:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

    .section .rodata
    .align 32
.Lone_eighth:
    .double 0.125, 0.125, 0.125, 0.125
.Lone_eighth_sd:
    .double 0.125

    .size heat3d, .-heat3d
