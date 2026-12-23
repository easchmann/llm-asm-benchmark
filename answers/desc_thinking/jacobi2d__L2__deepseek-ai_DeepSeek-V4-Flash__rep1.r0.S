    .text
    .globl jacobi2d
    .type jacobi2d, @function

# void jacobi2d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

jacobi2d:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $24, %rsp
    
    mov     %rdi, %r10        # tsteps
    mov     %rsi, %r11        # n
    mov     %rdx, %r12        # A pointer
    mov     %rcx, %r13        # B pointer
    
    # Calculate n-2 for bounds checks
    mov     %r11, %r14
    sub     $2, %r14          # r14 = n-2
    
    # We'll process multiple rows at a time for better performance
    # Process rows 1 to n-2 (inclusive), columns 1 to n-2
    
    # Loop over tsteps
    xor     %r15, %r15        # tstep counter
tstep_loop:
    cmp     %r10, %r15
    jge     end_tsteps
    
    # First half: compute B from A
    # Process rows 1 to n-2
    mov     $1, %rax          # row counter (i)
row_loop_B:
    cmp     %r14, %rax
    jg      end_row_B
    
    # Compute pointers for this row
    mov     %rax, %rbx
    imul    %r11, %rbx        # row * n
    mov     %rbx, %rcx
    lea     (%r12,%rbx,8), %rdx    # A[i][0]
    lea     (%r13,%rbx,8), %rcx    # B[i][0]
    
    # Process columns 1 to n-2
    mov     $1, %rsi          # column counter (j)
    
    # Handle columns using AVX2
col_loop_B:
    cmp     %r14, %rsi
    jg      next_row_B
    
    # Process 4 columns at a time when possible
    mov     %r14, %rdi
    sub     %rsi, %rdi
    cmp     $3, %rdi
    jl      scalar_B
    
    # Vectorized path: process 4 columns
    # Load A[i][j-1..j+2], A[i][j..j+3], A[i][j+1..j+4], A[i-1][j..j+3], A[i+1][j..j+3]
    
    # For row i: pointer to A[i][j-1]
    lea     -8(%rdx,%rsi,8), %rax   # A[i][j-1]
    vmovupd (%rax), %ymm0           # A[i][j-1..j+2]
    
    # A[i][j..j+3]
    lea     (%rdx,%rsi,8), %rax
    vmovupd (%rax), %ymm1
    
    # A[i][j+1..j+4]
    lea     8(%rdx,%rsi,8), %rax
    vmovupd (%rax), %ymm2
    
    # A[i-1][j..j+3] - need to subtract n from row index
    mov     %rbx, %rcx
    sub     %r11, %rcx
    lea     (%r12,%rcx,8), %rax
    lea     (%rax,%rsi,8), %rax
    vmovupd (%rax), %ymm3
    
    # A[i+1][j..j+3] - add n to row index
    mov     %rbx, %rcx
    add     %r11, %rcx
    lea     (%r12,%rcx,8), %rax
    lea     (%rax,%rsi,8), %rax
    vmovupd (%rax), %ymm4
    
    # Sum them: 0.2 * (A[i][j] + A[i][j-1] + A[i][j+1] + A[i-1][j] + A[i+1][j])
    vaddpd  %ymm1, %ymm0, %ymm0    # A[i][j] + A[i][j-1]
    vaddpd  %ymm2, %ymm0, %ymm0    # + A[i][j+1]
    vaddpd  %ymm3, %ymm0, %ymm0    # + A[i-1][j]
    vaddpd  %ymm4, %ymm0, %ymm0    # + A[i+1][j]
    vmulpd  .Lcoef(%rip), %ymm0, %ymm0   # * 0.2
    
    # Store to B[i][j..j+3]
    lea     (%r13,%rbx,8), %rax
    lea     (%rax,%rsi,8), %rax
    vmovupd %ymm0, (%rax)
    
    add     $4, %rsi
    jmp     col_loop_B
    
scalar_B:
    # Scalar fallback for remaining columns
    mov     %rsi, %rdi
scalar_loop_B:
    cmp     %r14, %rdi
    jg      next_row_B
    
    # Compute B[i][j] = 0.2 * (A[i][j] + A[i][j-1] + A[i][j+1] + A[i-1][j] + A[i+1][j])
    lea     (%rdx,%rdi,8), %rax     # A[i][j]
    movsd   (%rax), %xmm0
    movsd   -8(%rax), %xmm1         # A[i][j-1]
    addsd   %xmm1, %xmm0
    movsd   8(%rax), %xmm1          # A[i][j+1]
    addsd   %xmm1, %xmm0
    lea     -8(%rdx,%rbx,8), %rcx
    lea     (%rcx,%rdi,8), %rcx     # A[i-1][j]
    movsd   (%rcx), %xmm1
    addsd   %xmm1, %xmm0
    lea     8(%rdx,%rbx,8), %rcx
    lea     (%rcx,%rdi,8), %rcx     # A[i+1][j]
    movsd   (%rcx), %xmm1
    addsd   %xmm1, %xmm0
    movsd   .Lcoef(%rip), %xmm1
    mulsd   %xmm1, %xmm0
    
    lea     (%r13,%rbx,8), %rcx
    lea     (%rcx,%rdi,8), %rcx     # B[i][j]
    movsd   %xmm0, (%rcx)
    
    inc     %rdi
    jmp     scalar_loop_B
    
next_row_B:
    inc     %rax
    jmp     row_loop_B
    
end_row_B:
    
    # Second half: compute A from B (same pattern but swapping pointers)
    # Process rows 1 to n-2
    mov     $1, %rax          # row counter (i)
row_loop_A:
    cmp     %r14, %rax
    jg      end_row_A
    
    # Compute pointers for this row
    mov     %rax, %rbx
    imul    %r11, %rbx        # row * n
    mov     %rbx, %rcx
    lea     (%r13,%rbx,8), %rdx    # B[i][0]
    lea     (%r12,%rbx,8), %rcx    # A[i][0]
    
    # Process columns 1 to n-2
    mov     $1, %rsi          # column counter (j)
    
col_loop_A:
    cmp     %r14, %rsi
    jg      next_row_A
    
    # Process 4 columns at a time when possible
    mov     %r14, %rdi
    sub     %rsi, %rdi
    cmp     $3, %rdi
    jl      scalar_A
    
    # Vectorized path: process 4 columns
    lea     -8(%rdx,%rsi,8), %rax   # B[i][j-1]
    vmovupd (%rax), %ymm0
    lea     (%rdx,%rsi,8), %rax
    vmovupd (%rax), %ymm1
    lea     8(%rdx,%rsi,8), %rax
    vmovupd (%rax), %ymm2
    
    # B[i-1][j..j+3]
    mov     %rbx, %rcx
    sub     %r11, %rcx
    lea     (%r13,%rcx,8), %rax
    lea     (%rax,%rsi,8), %rax
    vmovupd (%rax), %ymm3
    
    # B[i+1][j..j+3]
    mov     %rbx, %rcx
    add     %r11, %rcx
    lea     (%r13,%rcx,8), %rax
    lea     (%rax,%rsi,8), %rax
    vmovupd (%rax), %ymm4
    
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0
    vmulpd  .Lcoef(%rip), %ymm0, %ymm0
    
    lea     (%r12,%rbx,8), %rax
    lea     (%rax,%rsi,8), %rax
    vmovupd %ymm0, (%rax)
    
    add     $4, %rsi
    jmp     col_loop_A
    
scalar_A:
    mov     %rsi, %rdi
scalar_loop_A:
    cmp     %r14, %rdi
    jg      next_row_A
    
    # Compute A[i][j] = 0.2 * (B[i][j] + B[i][j-1] + B[i][j+1] + B[i-1][j] + B[i+1][j])
    lea     (%rdx,%rdi,8), %rax     # B[i][j]
    movsd   (%rax), %xmm0
    movsd   -8(%rax), %xmm1
    addsd   %xmm1, %xmm0
    movsd   8(%rax), %xmm1
    addsd   %xmm1, %xmm0
    lea     -8(%rdx,%rbx,8), %rcx
    lea     (%rcx,%rdi,8), %rcx     # B[i-1][j]
    movsd   (%rcx), %xmm1
    addsd   %xmm1, %xmm0
    lea     8(%rdx,%rbx,8), %rcx
    lea     (%rcx,%rdi,8), %rcx     # B[i+1][j]
    movsd   (%rcx), %xmm1
    addsd   %xmm1, %xmm0
    movsd   .Lcoef(%rip), %xmm1
    mulsd   %xmm1, %xmm0
    
    lea     (%r12,%rbx,8), %rcx
    lea     (%rcx,%rdi,8), %rcx     # A[i][j]
    movsd   %xmm0, (%rcx)
    
    inc     %rdi
    jmp     scalar_loop_A
    
next_row_A:
    inc     %rax
    jmp     row_loop_A
    
end_row_A:
    
    inc     %r15
    jmp     tstep_loop

end_tsteps:
    add     $24, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .section .rodata
.Lcoef:
    .double 0.2
    .size jacobi2d, .-jacobi2d
