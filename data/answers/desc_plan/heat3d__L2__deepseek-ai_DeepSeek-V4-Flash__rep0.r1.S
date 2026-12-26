    .text
    .globl heat3d

# void heat3d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

heat3d:
    # Early exit if n < 3
    cmp $3, %rsi
    jl .Lreturn

    # Save callee-saved registers
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # Move arguments to callee-saved registers
    mov %rsi, %rbx          # rbx = n
    mov %rdi, %r15          # r15 = tsteps

    # Compute plane stride in elements: n*n
    mov %rbx, %r12          # r12 = n
    imul %rbx, %r12         # r12 = n*n

    # Byte offsets:
    # row_stride = n*8
    lea (%rbx,%rbx,8), %r9   # r9 = n*8
    # plane_stride = n*n*8
    lea (%r12,%r12,8), %r13  # r13 = n*n*8

    # Interior start offset in elements: (n*n + n + 1)
    lea 1(%r12,%rbx), %r11   # r11 = n*n + n + 1
    imul $8, %r11            # byte offset to (1,1,1)

    # Number of interior elements per row/col: n-2
    lea -2(%rbx), %r10       # r10 = n-2

.Ltstep_loop:
    test %r15, %r15
    jz .Ldone
    dec %r15

    # ========== Phase 1: B = stencil(A) ==========
    mov %rdx, %r14          # r14 = source pointer (A)
    add %r11, %r14          # r14 = A + offset(1,1,1)

    mov %r10, %rdi          # rdi = i_count = n-2

.Li_loop_1:
    mov %r10, %rsi          # rsi = j_count = n-2

.Lj_loop_1:
    # Process interior k values in blocks of 4 (AVX)
    mov %r10, %r8           # r8 = k_count = n-2
    mov %r8, %rax
    shr $2, %rax            # rax = vector_iterations = k_count/4
    test %rax, %rax
    jz .Ltail_1

.Lvec_loop_1:
    # Load center and six neighbors (vector of 4 doubles)
    vmovupd (%r14), %ymm0        # center A[i,j,k..k+3]
    vmovupd -8(%r14), %ymm1      # A[i,j,k-1..]
    vmovupd 8(%r14), %ymm2       # A[i,j,k+1..]
    vmovupd (%r14,%r13), %ymm3   # A[i+1,j,k..]
    mov %r14, %rax
    sub %r13, %rax
    vmovupd (%rax), %ymm4        # A[i-1,j,k..]
    vmovupd (%r14,%r9), %ymm5    # A[i,j+1,k..]
    mov %r14, %rax
    sub %r9, %rax
    vmovupd (%rax), %ymm6        # A[i,j-1,k..]

    # Sum neighbors: sum = prev_k + next_k + prev_i + next_i + prev_j + next_j
    vaddpd %ymm1, %ymm2, %ymm7
    vaddpd %ymm3, %ymm4, %ymm8
    vaddpd %ymm7, %ymm8, %ymm7
    vaddpd %ymm5, %ymm6, %ymm8
    vaddpd %ymm7, %ymm8, %ymm7

    # result = center + 0.125*(sum - 6*center)
    vmovapd .Lconst6(%rip), %ymm8
    vmulpd %ymm0, %ymm8, %ymm8   # 6*center
    vsubpd %ymm8, %ymm7, %ymm7   # sum - 6*center
    vmovapd .Lconst0125(%rip), %ymm8
    vmulpd %ymm8, %ymm7, %ymm7   # 0.125 * (sum - 6*center)
    vaddpd %ymm0, %ymm7, %ymm7

    # Store result to B at same relative position
    mov %rcx, %rax
    add %r11, %rax          # B + offset(1,1,1)
    mov %r14, %rdx
    sub %rdx, %rax          # rax = (B_start - A_current)
    add %r14, %rax          # rax = B + offset of current k
    vmovupd %ymm7, (%rax)

    # Advance by 4 doubles
    add $32, %r14
    dec %rax
    jnz .Lvec_loop_1

.Ltail_1:
    # Handle remaining k values (0..3) scalar
    mov %r10, %r8
    and $3, %r8
    test %r8, %r8
    jz .Lnext_j_1

.Lscalar_loop_1:
    movsd (%r14), %xmm0
    movsd -8(%r14), %xmm1
    movsd 8(%r14), %xmm2
    movsd (%r14,%r13), %xmm3      # i+1
    mov %r14, %rax
    sub %r13, %rax
    movsd (%rax), %xmm4           # i-1
    movsd (%r14,%r9), %xmm5       # j+1
    mov %r14, %rax
    sub %r9, %rax
    movsd (%rax), %xmm6           # j-1

    addsd %xmm1, %xmm2
    addsd %xmm3, %xmm4
    addsd %xmm2, %xmm4
    addsd %xmm5, %xmm6
    addsd %xmm4, %xmm6

    movsd .Lconst6s(%rip), %xmm7
    mulsd %xmm0, %xmm7
    subsd %xmm7, %xmm6
    movsd .Lconst0125s(%rip), %xmm7
    mulsd %xmm7, %xmm6
    addsd %xmm0, %xmm6

    mov %rcx, %rax
    add %r11, %rax
    mov %r14, %rdx
    sub %rdx, %rax
    add %r14, %rax
    movsd %xmm6, (%rax)

    add $8, %r14
    dec %r8
    jnz .Lscalar_loop_1

.Lnext_j_1:
    # Move to next j row
    add %r9, %r14
    dec %rsi
    jnz .Lj_loop_1

    # Move to next i plane
    add %r13, %r14
    dec %rdi
    jnz .Li_loop_1

    # ========== Phase 2: A = stencil(B) ==========
    # Swap source and dest
    mov %rcx, %r14          # source = B
    add %r11, %r14
    mov %rdx, %rcx          # dest = A (rcx now points to A)
    mov %r10, %rdi

.Li_loop_2:
    mov %r10, %rsi

.Lj_loop_2:
    mov %r10, %r8
    mov %r8, %rax
    shr $2, %rax
    test %rax, %rax
    jz .Ltail_2

.Lvec_loop_2:
    vmovupd (%r14), %ymm0
    vmovupd -8(%r14), %ymm1
    vmovupd 8(%r14), %ymm2
    vmovupd (%r14,%r13), %ymm3
    mov %r14, %rax
    sub %r13, %rax
    vmovupd (%rax), %ymm4
    vmovupd (%r14,%r9), %ymm5
    mov %r14, %rax
    sub %r9, %rax
    vmovupd (%rax), %ymm6

    vaddpd %ymm1, %ymm2, %ymm7
    vaddpd %ymm3, %ymm4, %ymm8
    vaddpd %ymm7, %ymm8, %ymm7
    vaddpd %ymm5, %ymm6, %ymm8
    vaddpd %ymm7, %ymm8, %ymm7

    vmovapd .Lconst6(%rip), %ymm8
    vmulpd %ymm0, %ymm8, %ymm8
    vsubpd %ymm8, %ymm7, %ymm7
    vmovapd .Lconst0125(%rip), %ymm8
    vmulpd %ymm8, %ymm7, %ymm7
    vaddpd %ymm0, %ymm7, %ymm7

    # Store to A
    mov %rcx, %rax
    add %r11, %rax
    mov %r14, %rdx
    sub %rdx, %rax
    add %r14, %rax
    vmovupd %ymm7, (%rax)

    add $32, %r14
    dec %rax
    jnz .Lvec_loop_2

.Ltail_2:
    mov %r10, %r8
    and $3, %r8
    test %r8, %r8
    jz .Lnext_j_2

.Lscalar_loop_2:
    movsd (%r14), %xmm0
    movsd -8(%r14), %xmm1
    movsd 8(%r14), %xmm2
    movsd (%r14,%r13), %xmm3
    mov %r14, %rax
    sub %r13, %rax
    movsd (%rax), %xmm4
    movsd (%r14,%r9), %xmm5
    mov %r14, %rax
    sub %r9, %rax
    movsd (%rax), %xmm6

    addsd %xmm1, %xmm2
    addsd %xmm3, %xmm4
    addsd %xmm2, %xmm4
    addsd %xmm5, %xmm6
    addsd %xmm4, %xmm6

    movsd .Lconst6s(%rip), %xmm7
    mulsd %xmm0, %xmm7
    subsd %xmm7, %xmm6
    movsd .Lconst0125s(%rip), %xmm7
    mulsd %xmm7, %xmm6
    addsd %xmm0, %xmm6

    mov %rcx, %rax
    add %r11, %rax
    mov %r14, %rdx
    sub %rdx, %rax
    add %r14, %rax
    movsd %xmm6, (%rax)

    add $8, %r14
    dec %r8
    jnz .Lscalar_loop_2

.Lnext_j_2:
    add %r9, %r14
    dec %rsi
    jnz .Lj_loop_2

    add %r13, %r14
    dec %rdi
    jnz .Li_loop_2

    # Restore rcx and rdx for next iteration (swap back)
    mov %rcx, %rdx
    jmp .Ltstep_loop

.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
.Lreturn:
    ret

    .section .rodata
    .align 32
.Lconst0125:
    .double 0.125, 0.125, 0.125, 0.125
.Lconst6:
    .double 6.0, 6.0, 6.0, 6.0
.Lconst0125s:
    .double 0.125
.Lconst6s:
    .double 6.0
