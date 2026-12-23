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
    
    # Load constant 0.2 into xmm15 (used for scalar operations)
    movsd   .Lcoef(%rip), %xmm15
    
    # Loop over tsteps
    xor     %r15, %r15        # tstep counter
tstep_loop:
    cmp     %r10, %r15
    jge     end_tsteps
    
    # First half: compute B from A
    mov     $1, %rax          # row counter (i)
row_loop_B:
    cmp     %r14, %rax
    jg      end_row_B
    
    # Compute pointers for this row
    mov     %rax, %rbx
    imul    %r11, %rbx        # row * n
    lea     (%r12,%rbx,8), %rdx    # A[i][0]
    lea     (%r13,%rbx,8), %rcx    # B[i][0]
    
    # Process columns 1 to n-2
    mov     $1, %rsi          # column counter (j)
    
col_loop_B:
    cmp     %r14, %rsi
    jg      next_row_B
    
    # Process 4 columns at a time when possible
    mov     %r14, %rdi
    sub     %rsi, %rdi
    cmp     $3, %rdi
    jl      scalar_B
    
    # Vectorized path: process 4 columns
    lea     -8(%rdx,%rsi,8), %rax   # A[i][j-1]
    vmovupd (%rax), %ymm0           # A[i][j-1..j+2]
    
    lea     (%rdx,%rsi,8), %rax
    vmovupd (%rax), %ymm1           # A[i][j..j+3]
    
    lea     8(%rdx,%rsi,8), %rax
    vmovupd (%rax), %ymm2           # A[i][j+1..j+4]
    
    # A[i-1][j..j+3]
    mov     %rbx, %rcx
    sub     %r11, %rcx
    lea     (%r12,%rcx,8), %rax
    lea     (%rax,%rsi,8), %rax
    vmovupd (%rax), %ymm3
    
    # A[i+1][j..j+3]
    mov     %rbx, %rcx
    add     %r11, %rcx
    lea     (%r12,%rcx,8), %rax
    lea     (%rax,%rsi,8), %rax
    vmovupd (%rax), %ymm4
    
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0
    vmulpd  .Lcoef(%rip), %ymm0, %ymm0
    
    lea     (%r13,%rbx,8), %rax
    lea     (%rax,%rsi,8), %rax
    vmovupd %ymm0, (%rax)
    
    add     $4, %rsi
    jmp     col_loop_B
    
scalar_B:
    mov     %rsi, %rdi
scalar_loop_B:
    cmp     %r14, %rdi
    jg      next_row_B
    
    # B[i][j] = 0.2*(A[i][j]+A[i][j-1]+A[i][j+1]+A[i-1][j]+A[i+1][j])
    lea     (%rdx,%rdi,8), %rax
    movsd   (%rax), %xmm0
    movsd   -8(%rax), %xmm1
    addsd   %xmm1, %xmm0
    movsd   8(%rax), %xmm1
    addsd   %xmm1, %xmm0
    lea     -8(%rdx,%rbx,8), %rcx
    lea     (%rcx,%rdi,8), %rcx
    movsd   (%rcx), %xmm1
    addsd   %xmm1, %xmm0
    lea     8(%rdx,%rbx,8), %rcx
    lea     (%rcx,%rdi,8), %rcx
    movsd   (%rcx), %xmm1
    addsd   %xmm1, %xmm0
    mulsd   %xmm15, %xmm0
    
    lea     (%r13,%rbx,8), %rcx
    lea     (%rcx,%rdi,8), %rcx
    movsd   %xmm0, (%rcx)
    
    inc     %rdi
    jmp     scalar_loop_B
    
next_row_B:
    inc     %rax
    jmp     row_loop_B
    
end_row_B:
    
    # Second half: compute A from B
    mov     $1, %rax          # row counter
row_loop_A:
    cmp     %r14, %rax
    jg      end_row_A
    
    mov     %rax, %rbx
    imul    %r11, %rbx
    lea     (%r13,%rbx,8), %rdx    # B[i][0]
    lea     (%r12,%rbx,8), %rcx    # A[i][0]
    
    mov     $1, %rsi
col_loop_A:
    cmp     %r14, %rsi
    jg      next_row_A
    
    mov     %r14, %rdi
    sub     %rsi, %rdi
    cmp     $3, %rdi
    jl      scalar_A
    
    lea     -8(%rdx,%rsi,8), %rax
    vmovupd (%rax), %ymm0
    lea     (%rdx,%rsi,8), %rax
    vmovupd (%rax), %ymm1
    lea     8(%rdx,%rsi,8), %rax
    vmovupd (%rax), %ymm2
    
    mov     %rbx, %rcx
    sub     %r11, %rcx
    lea     (%r13,%rcx,8), %rax
    lea     (%rax,%rsi,8), %rax
    vmovupd (%rax), %ymm3
    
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
    
    lea     (%rdx,%rdi,8), %rax
    movsd   (%rax), %xmm0
    movsd   -8(%rax), %xmm1
    addsd   %xmm1, %xmm0
    movsd   8(%rax), %xmm1
    addsd   %xmm1, %xmm0
    lea     -8(%rdx,%rbx,8), %rcx
    lea     (%rcx,%rdi,8), %rcx
    movsd   (%rcx), %xmm1
    addsd   %xmm1, %xmm0
    lea     8(%rdx,%rbx,8), %rcx
    lea     (%rcx,%rdi,8), %rcx
    movsd   (%rcx), %xmm1
    addsd   %xmm1, %xmm0
    mulsd   %xmm15, %xmm0
    
    lea     (%r12,%rbx,8), %rcx
    lea     (%rcx,%rdi,8), %rcx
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
