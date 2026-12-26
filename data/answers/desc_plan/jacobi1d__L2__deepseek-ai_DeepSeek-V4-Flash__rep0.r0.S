.globl jacobi1d
.text

# void jacobi1d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

# Constants
.set INV3, 0x3FD5555555555555   # 1/3 in double precision

jacobi1d:
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14

    # Move arguments to callee-saved registers
    movq %rdi, %rbx          # rbx = tsteps
    movq %rsi, %rbp          # rbp = n
    movq %rdx, %r12          # r12 = A
    movq %rcx, %r13          # r13 = B

    # Compute interior count = n - 2
    subq $2, %rbp            # rbp = n - 2 (interior points)

    # Load 1/3 constant into xmm0 (broadcast for AVX)
    movq $INV3, %rax
    vmovq %rax, %xmm0
    vbroadcastsd %xmm0, %ymm0  # ymm0 = {1/3, 1/3, 1/3, 1/3}

    # Number of vector iterations = (n-2) / 4 (AVX width)
    movq %rbp, %r8           # r8 = interior count
    movq %r8, %rax
    shrq $2, %rax            # rax = floor((n-2)/4)
    movq %rax, %r14          # r14 = vector iterations count

    # Remainder elements = (n-2) % 4
    andq $3, %r8             # r8 = remainder (0-3)

    # Outer loop over tsteps
    xorq %r9, %r9            # r9 = step counter (use as temp)
    movq %rbx, %r10          # r10 = tsteps (save for loop)

.Louter_loop:
    testq %r10, %r10
    jz .Ldone

    # Pass 1: Update B from A
    movq %r12, %rdx          # rdx = A base
    movq %r13, %rcx          # rcx = B base
    movq %r14, %r11          # r11 = vector iterations
    testq %r11, %r11
    jz .Lpass1_tail

.Lpass1_vec_loop:
    # Load A[i-1], A[i], A[i+1] for i = 1,5,9,...
    vmovupd -8(%rdx), %ymm1    # ymm1 = A[i-1] (offset -8 relative to rdx)
    vmovupd (%rdx), %ymm2      # ymm2 = A[i]
    vmovupd 8(%rdx), %ymm3     # ymm3 = A[i+1]
    vaddpd %ymm1, %ymm2, %ymm4 # ymm4 = A[i-1]+A[i]
    vaddpd %ymm3, %ymm4, %ymm4 # ymm4 = A[i-1]+A[i]+A[i+1]
    vmulpd %ymm0, %ymm4, %ymm4 # ymm4 = ... / 3
    vmovupd %ymm4, (%rcx)      # store to B[i]

    addq $32, %rdx             # advance A pointer by 4 doubles
    addq $32, %rcx             # advance B pointer by 4 doubles
    decq %r11
    jnz .Lpass1_vec_loop

.Lpass1_tail:
    # Handle remaining elements (0-3)
    movq %r12, %rdx
    movq %r13, %rcx
    movq %r8, %r11             # remainder count
    testq %r11, %r11
    jz .Lpass2_start

.Lpass1_tail_loop:
    # Process one element: B[i] = (A[i-1]+A[i]+A[i+1])/3
    vmovsd -8(%rdx), %xmm1
    vmovsd (%rdx), %xmm2
    vmovsd 8(%rdx), %xmm3
    vaddsd %xmm1, %xmm2, %xmm4
    vaddsd %xmm3, %xmm4, %xmm4
    vmulsd %xmm0, %xmm4, %xmm4
    vmovsd %xmm4, (%rcx)

    addq $8, %rdx
    addq $8, %rcx
    decq %r11
    jnz .Lpass1_tail_loop

.Lpass2_start:
    # Pass 2: Update A from B
    movq %r13, %rdx          # rdx = B base
    movq %r12, %rcx          # rcx = A base
    movq %r14, %r11          # r11 = vector iterations
    testq %r11, %r11
    jz .Lpass2_tail

.Lpass2_vec_loop:
    # Load B[i-1], B[i], B[i+1] for i = 1,5,9,...
    vmovupd -8(%rdx), %ymm1    # ymm1 = B[i-1]
    vmovupd (%rdx), %ymm2      # ymm2 = B[i]
    vmovupd 8(%rdx), %ymm3     # ymm3 = B[i+1]
    vaddpd %ymm1, %ymm2, %ymm4
    vaddpd %ymm3, %ymm4, %ymm4
    vmulpd %ymm0, %ymm4, %ymm4
    vmovupd %ymm4, (%rcx)      # store to A[i]

    addq $32, %rdx
    addq $32, %rcx
    decq %r11
    jnz .Lpass2_vec_loop

.Lpass2_tail:
    movq %r13, %rdx
    movq %r12, %rcx
    movq %r8, %r11             # remainder count
    testq %r11, %r11
    jz .Lstep_done

.Lpass2_tail_loop:
    vmovsd -8(%rdx), %xmm1
    vmovsd (%rdx), %xmm2
    vmovsd 8(%rdx), %xmm3
    vaddsd %xmm1, %xmm2, %xmm4
    vaddsd %xmm3, %xmm4, %xmm4
    vmulsd %xmm0, %xmm4, %xmm4
    vmovsd %xmm4, (%rcx)

    addq $8, %rdx
    addq $8, %rcx
    decq %r11
    jnz .Lpass2_tail_loop

.Lstep_done:
    decq %r10                 # step counter--
    jmp .Louter_loop

.Ldone:
    # Restore callee-saved registers
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
