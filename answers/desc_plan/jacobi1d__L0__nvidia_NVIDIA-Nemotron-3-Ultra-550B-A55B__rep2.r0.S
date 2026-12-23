.section .rodata
.align 8
one_third:
    .double 0.33333333333333333333   # 1.0/3.0

.section .text
.align 16
.globl jacobi1d
.type jacobi1d, @function
jacobi1d:
    # Prologue: save callee-saved registers
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Argument assignment (System V AMD64 ABI)
    # RDI = tsteps, RSI = n, RDX = A, RCX = B
    mov     %rdi, %rbx          # RBX = tsteps (outer loop counter)
    mov     %rsi, %r12          # R12 = n (will be used to compute vec_cnt/rem)
    mov     %rdx, %r14          # R14 = base pointer of A
    mov     %rcx, %r15          # R15 = base pointer of B

    # Compute vec_cnt = (n-2)/4 and rem = (n-2)%4, store in R12 and R13
    lea     -2(%r12), %rax      # RAX = n-2
    xor     %rdx, %rdx
    mov     $4, %rcx
    div     %rcx                # RAX = (n-2)/4, RDX = (n-2)%4
    mov     %rax, %r12          # R12 = vec_cnt (preserved across inner loops)
    mov     %rdx, %r13          # R13 = rem     (preserved across inner loops)

    # Load constant 1.0/3.0 into YMM0 (broadcast to all 4 lanes)
    vmovsd  one_third(%rip), %xmm0
    vbroadcastsd %xmm0, %ymm0

.outer_loop:
    # ===== First inner loop: B[i] = (A[i-1]+A[i]+A[i+1])/3 =====
    # Vectorised part (4 doubles per iteration)
    mov     %r12, %rcx          # RCX = vector loop counter
    test    %rcx, %rcx
    jz      .first_scalar_prep
    mov     $8, %rax            # RAX = byte offset for i=1 (1*sizeof(double))

.first_vector_loop:
    vmovupd -8(%r14,%rax), %ymm1    # load A[i-1 .. i+2]
    vmovupd (%r14,%rax), %ymm2      # load A[i   .. i+3]
    vmovupd 8(%r14,%rax), %ymm3     # load A[i+1 .. i+4]
    vaddpd  %ymm2, %ymm1, %ymm1     # ymm1 = A[i-1]+A[i]
    vaddpd  %ymm3, %ymm1, %ymm1     # ymm1 = A[i-1]+A[i]+A[i+1]
    vmulpd  %ymm0, %ymm1, %ymm1     # ymm1 = (sum)/3
    vmovupd %ymm1, (%r15,%rax)      # store to B[i .. i+3]
    add     $32, %rax               # advance offset by 4*8 bytes
    dec     %rcx
    jnz     .first_vector_loop

.first_scalar_prep:
    # Scalar remainder (1–3 elements)
    mov     %r13, %rdx          # RDX = scalar loop counter
    test    %rdx, %rdx
    jz      .second_vector_prep
    # If vector loop was skipped, RAX is still 8 (set above before test).
    # If vector loop ran, RAX already points to first remainder element.

.first_scalar_loop:
    vmovsd  -8(%r14,%rax), %xmm1      # A[i-1]
    vmovsd  (%r14,%rax), %xmm2        # A[i]
    vmovsd  8(%r14,%rax), %xmm3       # A[i+1]
    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm3, %xmm1, %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1       # multiply by 1/3 (low lane of ymm0)
    vmovsd  %xmm1, (%r15,%rax)        # store to B[i]
    add     $8, %rax
    dec     %rdx
    jnz     .first_scalar_loop

    # ===== Second inner loop: A[i] = (B[i-1]+B[i]+B[i+1])/3 =====
.second_vector_prep:
    mov     %r12, %rcx          # restore vector counter
    test    %rcx, %rcx
    jz      .second_scalar_prep
    mov     $8, %rax            # reset offset to 8

.second_vector_loop:
    vmovupd -8(%r15,%rax), %ymm1    # load B[i-1 .. i+2]
    vmovupd (%r15,%rax), %ymm2      # load B[i   .. i+3]
    vmovupd 8(%r15,%rax), %ymm3     # load B[i+1 .. i+4]
    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm3, %ymm1, %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r14,%rax)      # store to A[i .. i+3]
    add     $32, %rax
    dec     %rcx
    jnz     .second_vector_loop

.second_scalar_prep:
    mov     %r13, %rdx          # restore scalar counter
    test    %rdx, %rdx
    jz      .outer_loop_end
    # RAX is correctly positioned (either 8 or after vector loop)

.second_scalar_loop:
    vmovsd  -8(%r15,%rax), %xmm1      # B[i-1]
    vmovsd  (%r15,%rax), %xmm2        # B[i]
    vmovsd  8(%r15,%rax), %xmm3       # B[i+1]
    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm3, %xmm1, %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r14,%rax)        # store to A[i]
    add     $8, %rax
    dec     %rdx
    jnz     .second_scalar_loop

.outer_loop_end:
    dec     %rbx
    jnz     .outer_loop

    # Epilogue: restore callee-saved registers and return
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

.size jacobi1d, .-jacobi1d
