    .text
    .globl jacobi2d
    .type jacobi2d, @function

# Function signature: jacobi2d(long tsteps, long n, double *A, double *B)
# Arguments:
#   %rdi = tsteps (long)
#   %rsi = n (long)
#   %rdx = A (double *)
#   %rcx = B (double *)

jacobi2d:
    push    %rbx            # Save callee-saved registers
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Move arguments to registers we'll use
    mov     %rdi, %r12      # r12 = tsteps
    mov     %rsi, %r13      # r13 = n
    mov     %rdx, %r14      # r14 = A
    mov     %rcx, %r15      # r15 = B

    # If tsteps <= 0 or n < 3, return immediately
    cmpq    $0, %r12
    jle     .jacobi_done
    cmpq    $3, %r13
    jl      .jacobi_done

    # Load 0.2 into a vector register
    movabsq $0x3FC999999999999A, %rax  # 0.2 in double
    movq    %rax, %xmm0
    punpckldq %xmm0, %xmm0
    punpcklqdq %xmm0, %xmm0    # Broadcast 0.2 to all lanes in ymm0 (lower 128 bits)

    # Main time loop
    mov     %r12, %rbx       # rbx = tsteps (loop counter)
.jacobi_time_loop:

    # =================== A -> B update ===================
    # For i = 1 to n-2, for j = 1 to n-2:
    #   B[i*n + j] = 0.2 * (A[i*n+j] + A[i*n+j-1] + A[i*n+j+1] + A[(i+1)*n+j] + A[(i-1)*n+j])

    mov     $1, %r8          # i = 1
.jacobi_i_loop_A2B:
    # r8 = i
    mov     %r8, %rax
    add     $1, %rax
    cmp     %r13, %rax       # if i+1 >= n, done
    jge     .jacobi_i_loop_A2B_done

    # Precompute offsets
    mov     %r8, %rax
    imul    %r13, %rax       # rax = i * n
    mov     %rax, %r10       # r10 = i * n (offset to row i)
    mov     %rax, %r11
    add     %r13, %r11       # r11 = (i+1) * n (offset to row i+1)
    mov     %rax, %rsi
    sub     %r13, %rsi       # rsi = (i-1) * n (offset to row i-1)

    # Compute n-2 for j loop bound
    mov     %r13, %r9
    sub     $2, %r9          # r9 = n-2 (upper index inclusive)

    mov     $1, %rdi         # j = 1
.jacobi_j_loop_A2B:
    cmp     %r9, %rdi
    jg      .jacobi_j_loop_A2B_done

    # Compute pointers
    # A[i*n + j]
    mov     %r10, %rdx
    add     %rdi, %rdx
    mov     %r14, %r12
    add     %rdx, %r12       # r12 = &A[i*n + j]

    # Load 5 values from A
    movsd   (%r12), %xmm1          # A[i*n+j]
    movsd   -8(%r12), %xmm2        # A[i*n+j-1]
    movsd   8(%r12), %xmm3         # A[i*n+j+1]
    
    # A[(i+1)*n + j] = A[(i+1)*n + j]
    mov     %r11, %rdx
    add     %rdi, %rdx
    mov     %r14, %rcx
    add     %rdx, %rcx
    movsd   (%rcx), %xmm4          # A[(i+1)*n + j]
    
    # A[(i-1)*n + j]
    mov     %rsi, %rdx
    add     %rdi, %rdx
    mov     %r14, %rcx
    add     %rdx, %rcx
    movsd   (%rcx), %xmm5          # A[(i-1)*n + j]

    # Sum and multiply by 0.2
    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1
    addsd   %xmm4, %xmm1
    addsd   %xmm5, %xmm1
    mulsd   %xmm0, %xmm1          # * 0.2

    # Store to B[i*n + j]
    mov     %r10, %rdx
    add     %rdi, %rdx
    mov     %r15, %rcx
    add     %rdx, %rcx
    movsd   %xmm1, (%rcx)

    add     $1, %rdi
    jmp     .jacobi_j_loop_A2B

.jacobi_j_loop_A2B_done:
    add     $1, %r8
    jmp     .jacobi_i_loop_A2B

.jacobi_i_loop_A2B_done:

    # =================== B -> A update ===================
    # For i = 1 to n-2, for j = 1 to n-2:
    #   A[i*n + j] = 0.2 * (B[i*n+j] + B[i*n+j-1] + B[i*n+j+1] + B[(i+1)*n+j] + B[(i-1)*n+j])

    mov     $1, %r8          # i = 1
.jacobi_i_loop_B2A:
    mov     %r8, %rax
    add     $1, %rax
    cmp     %r13, %rax
    jge     .jacobi_i_loop_B2A_done

    # Precompute offsets
    mov     %r8, %rax
    imul    %r13, %rax       # rax = i * n
    mov     %rax, %r10       # r10 = i * n
    mov     %rax, %r11
    add     %r13, %r11       # r11 = (i+1) * n
    mov     %rax, %rsi
    sub     %r13, %rsi       # rsi = (i-1) * n

    mov     %r13, %r9
    sub     $2, %r9          # r9 = n-2

    mov     $1, %rdi         # j = 1
.jacobi_j_loop_B2A:
    cmp     %r9, %rdi
    jg      .jacobi_j_loop_B2A_done

    # B[i*n + j]
    mov     %r10, %rdx
    add     %rdi, %rdx
    mov     %r15, %r12
    add     %rdx, %r12

    movsd   (%r12), %xmm1
    movsd   -8(%r12), %xmm2
    movsd   8(%r12), %xmm3
    
    mov     %r11, %rdx
    add     %rdi, %rdx
    mov     %r15, %rcx
    add     %rdx, %rcx
    movsd   (%rcx), %xmm4
    
    mov     %rsi, %rdx
    add     %rdi, %rdx
    mov     %r15, %rcx
    add     %rdx, %rcx
    movsd   (%rcx), %xmm5

    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1
    addsd   %xmm4, %xmm1
    addsd   %xmm5, %xmm1
    mulsd   %xmm0, %xmm1

    mov     %r10, %rdx
    add     %rdi, %rdx
    mov     %r14, %rcx
    add     %rdx, %rcx
    movsd   %xmm1, (%rcx)

    add     $1, %rdi
    jmp     .jacobi_j_loop_B2A

.jacobi_j_loop_B2A_done:
    add     $1, %r8
    jmp     .jacobi_i_loop_B2A

.jacobi_i_loop_B2A_done:

    # Decrement time loop counter
    sub     $1, %rbx
    jnz     .jacobi_time_loop

.jacobi_done:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size jacobi2d, .-jacobi2d
