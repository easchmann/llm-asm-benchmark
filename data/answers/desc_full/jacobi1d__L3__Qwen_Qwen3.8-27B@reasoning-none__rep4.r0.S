    .text
    .globl jacobi1d
    .type jacobi1d, @function

jacobi1d:
    # Arguments (System V ABI):
    # %rdi = tsteps
    # %rsi = n
    # %rdx = A
    # %rcx = B
    #
    # We need to save: %rbx, %rbp, %r12, %r13, %r14, %r15 (callee-saved)
    # And any XMM/YMM registers we use.
    
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    mov     %rsp, %rbp
    
    # Save original argument values
    mov     %rdi, %r12      # tsteps
    mov     %rsi, %r13      # n
    mov     %rdx, %r14      # A pointer
    mov     %rcx, %r15      # B pointer
    
    # Loop counter for tsteps
    mov     %r12, %rcx      # rcx = tsteps (loop counter)
    
    test    %rcx, %rcx
    jle     .Ldone
    
.Louter_loop:
    # For each timestep, do two sweeps:
    #   1. B[1..n-2] = (A[i-1] + A[i] + A[i+1]) / 3
    #   2. A[1..n-2] = (B[i-1] + B[i] + B[i+1]) / 3
    
    # Sweep 1: compute B from A
    #   for i = 1 to n-2:
    #       B[i] = (A[i-1] + A[i] + A[i+1]) / 3
    
    # We'll use a scalar loop for clarity, but could vectorize.
    # For a clean implementation, let's do scalar with SSE for the division.
    
    mov     %r13, %rax
    sub     $2, %rax        # rax = n - 2, which is the last interior index (i goes from 1 to n-2)
    test    %rax, %rax
    jle     .Lsweep2        # if n-2 <= 0, skip (but n >= 3 so this shouldn't happen)
    
    # i starts at 1, goes up to n-2
    mov     $1, %rax        # rax = i = 1
    
.Lsweep1_loop:
    # B[i] = (A[i-1] + A[i] + A[i+1]) / 3
    # Address: A + (i-1)*8, A + i*8, A + (i+1)*8
    #           B + i*8
    
    lea     (%r14, %rax, 8), %rdx     # rdx = A + i*8
    lea     -8(%rdx), %rsi            # rsi = A + (i-1)*8
    lea     8(%rdx), %rbx             # rbx = A + (i+1)*8
    
    movsd   (%rsi), %xmm0             # xmm0 = A[i-1]
    addsd   (%rdx), %xmm0             # xmm0 = A[i-1] + A[i]
    addsd   (%rbx), %xmm0             # xmm0 = A[i-1] + A[i] + A[i+1]
    
    # divide by 3: multiply by (1.0/3.0)
    # Use a constant. We can load from memory or use a shuffle.
    # Let's use a constant in memory.
    
    .section .rodata
    .align 8
.Lconst_1_3:
    .quad   0x3FD5555555555555  # 1/3.0 in double precision
    .section .text
    
    movsd   .Lconst_1_3, %xmm1
    mulsd   %xmm1, %xmm0
    
    lea     (%r15, %rax, 8), %rdx     # rdx = B + i*8
    movsd   %xmm0, (%rdx)             # B[i] = result
    
    inc     %rax
    cmp     $1, %rax
    # We need i <= n-2, i.e., rax <= n-2
    # We stored n-2 earlier but overwrote rax. Let's reload.
    mov     %r13, %rbx
    sub     $2, %rbx        # rbx = n - 2
    cmp     %rbx, %rax
    jle     .Lsweep1_loop
    
.Lsweep2:
    # Sweep 2: compute A from B
    #   for i = 1 to n-2:
    #       A[i] = (B[i-1] + B[i] + B[i+1]) / 3
    
    mov     %r13, %rax
    sub     $2, %rax        # rax = n - 2
    test    %rax, %rax
    jle     .Ldec_step
    
    mov     $1, %rax        # rax = i = 1
    
.Lsweep2_loop:
    # A[i] = (B[i-1] + B[i] + B[i+1]) / 3
    lea     (%r15, %rax, 8), %rdx     # rdx = B + i*8
    lea     -8(%rdx), %rsi            # rsi = B + (i-1)*8
    lea     8(%rdx), %rbx             # rbx = B + (i+1)*8
    
    movsd   (%rsi), %xmm0             # xmm0 = B[i-1]
    addsd   (%rdx), %xmm0             # xmm0 = B[i-1] + B[i]
    addsd   (%rbx), %xmm0             # xmm0 = B[i-1] + B[i] + B[i+1]
    
    mulsd   .Lconst_1_3, %xmm0
    
    lea     (%r14, %rax, 8), %rdx     # rdx = A + i*8
    movsd   %xmm0, (%rdx)             # A[i] = result
    
    inc     %rax
    mov     %r13, %rbx
    sub     $2, %rbx        # rbx = n - 2
    cmp     %rbx, %rax
    jle     .Lsweep2_loop
    
.Ldec_step:
    dec     %rcx
    jg      .Louter_loop
    
.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size jacobi1d, .-jacobi1d
