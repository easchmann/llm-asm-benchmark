    .text
    .globl jacobi1d
    .type jacobi1d, @function

# void jacobi1d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

jacobi1d:
    # Save callee-saved registers (none used, but we'll be safe)
    pushq %rbp
    movq %rsp, %rbp

    # r8 = tsteps
    movq %rdi, %r8
    # r9 = n
    movq %rsi, %r9
    # r9 = n - 2  (number of interior points)
    subq $2, %r9

    # If count <= 0, return (not expected, but safe)
    testq %r9, %r9
    jle .Lreturn

    # Load constant 1/3 into ymm3 for vector operations
    vbroadcastsd .Lc_1_3(%rip), %ymm3

.Ltstep_loop:
    # ---------- First sweep: B[i] = (A[i-1] + A[i] + A[i+1]) / 3 ----------
    # i starts at 1
    movq $1, %r10                # r10 = current index i
    # Chunk count for vector part
    movq %r9, %r11
    shrq $2, %r11               # r11 = count / 4

    testq %r11, %r11
    je .Lb_scalar                # if less than 4 elements, skip vector loop

.Lb_vector_loop:
    # Load A[i-1..i+2], A[i..i+3], A[i+1..i+4]
    leaq -8(%rdx, %r10, 8), %rax
    vmovupd (%rax), %ymm0        # ymm0 = A[i-1..i+2]
    leaq (%rdx, %r10, 8), %rax
    vmovupd (%rax), %ymm1        # ymm1 = A[i..i+3]
    leaq 8(%rdx, %r10, 8), %rax
    vmovupd (%rax), %ymm2        # ymm2 = A[i+1..i+4]

    # ymm0 = A[i-1] + A[i] + A[i+1]  (element-wise)
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0

    # Multiply by 1/3
    vmulpd %ymm3, %ymm0, %ymm0

    # Store to B[i..i+3]
    leaq (%rcx, %r10, 8), %rax
    vmovupd %ymm0, (%rax)

    addq $4, %r10               # i += 4
    decq %r11
    jnz .Lb_vector_loop

.Lb_scalar:
    # Handle remaining elements (if any)
    cmpq %r9, %r10
    jg .Lb_done                 # if i > count, done

.Lb_scalar_loop:
    # B[i] = (A[i-1] + A[i] + A[i+1]) * (1/3)
    leaq -8(%rdx, %r10, 8), %rax
    movsd (%rax), %xmm0         # load A[i-1]
    leaq (%rdx, %r10, 8), %rax
    addsd (%rax), %xmm0         # + A[i]
    leaq 8(%rdx, %r10, 8), %rax
    addsd (%rax), %xmm0         # + A[i+1]
    mulsd .Lc_1_3(%rip), %xmm0  # * (1/3)

    leaq (%rcx, %r10, 8), %rax
    movsd %xmm0, (%rax)         # store to B[i]

    incq %r10
    cmpq %r9, %r10
    jle .Lb_scalar_loop

.Lb_done:
    # ---------- Second sweep: A[i] = (B[i-1] + B[i] + B[i+1]) / 3 ----------
    movq $1, %r10               # reset i = 1
    movq %r9, %r11
    shrq $2, %r11               # r11 = count / 4

    testq %r11, %r11
    je .La_scalar

.La_vector_loop:
    # Load B[i-1..i+2], B[i..i+3], B[i+1..i+4]
    leaq -8(%rcx, %r10, 8), %rax
    vmovupd (%rax), %ymm0        # ymm0 = B[i-1..i+2]
    leaq (%rcx, %r10, 8), %rax
    vmovupd (%rax), %ymm1        # ymm1 = B[i..i+3]
    leaq 8(%rcx, %r10, 8), %rax
    vmovupd (%rax), %ymm2        # ymm2 = B[i+1..i+4]

    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vmulpd %ymm3, %ymm0, %ymm0

    leaq (%rdx, %r10, 8), %rax
    vmovupd %ymm0, (%rax)        # store to A[i..i+3]

    addq $4, %r10
    decq %r11
    jnz .La_vector_loop

.La_scalar:
    cmpq %r9, %r10
    jg .La_done

.La_scalar_loop:
    # A[i] = (B[i-1] + B[i] + B[i+1]) * (1/3)
    leaq -8(%rcx, %r10, 8), %rax
    movsd (%rax), %xmm0         # load B[i-1]
    leaq (%rcx, %r10, 8), %rax
    addsd (%rax), %xmm0         # + B[i]
    leaq 8(%rcx, %r10, 8), %rax
    addsd (%rax), %xmm0         # + B[i+1]
    mulsd .Lc_1_3(%rip), %xmm0  # * (1/3)

    leaq (%rdx, %r10, 8), %rax
    movsd %xmm0, (%rax)         # store to A[i]

    incq %r10
    cmpq %r9, %r10
    jle .La_scalar_loop

.La_done:
    # Decrement tsteps counter
    decq %r8
    jnz .Ltstep_loop

.Lreturn:
    # Restore stack and return
    leave
    ret

.size jacobi1d, .-jacobi1d

    .section .rodata
    .align 8
.Lc_1_3:
    .double 0.3333333333333333
