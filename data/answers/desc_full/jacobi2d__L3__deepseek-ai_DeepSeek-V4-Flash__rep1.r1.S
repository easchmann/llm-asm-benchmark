    .text
    .globl  jacobi2d
    .type   jacobi2d, @function

# void jacobi2d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

jacobi2d:
    push    %rbp
    mov     %rsp, %rbp
    
    # Save callee-saved registers
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    
    # Load parameters
    mov     %rdi, %r15        # r15 = tsteps
    mov     %rsi, %r14        # r14 = n
    mov     %rdx, %r13        # r13 = A
    mov     %rcx, %r12        # r12 = B
    
    # Compute row stride in bytes: n * 8
    shl     $3, %r14          # r14 = n * 8 (bytes per row)
    
    # Load 0.2 into register for multiplication
    mov     $0x3FC999999999999A, %rax
    movq    %rax, %xmm5       # xmm5 = 0.2 (double)
    
    # n-2 = number of interior rows/cols
    mov     %r14, %r11        # r11 = n*8 (row stride in bytes)
    sub     $16, %r11         # r11 = (n-2)*8 bytes, distance from one interior row to next
    
    # Loop over tsteps
.Ltstep_loop:
    test    %r15, %r15
    jz      .Ldone
    dec     %r15
    
    # --- Update B from A ---
    # Row pointer for source A
    lea     (%r13), %rbx      # rbx = A
    add     $8, %rbx          # rbx = A + 8 (column 1)
    # Row pointer for destination B
    lea     (%r12), %rcx      # rcx = B
    add     $8, %rcx          # rcx = B + 8 (column 1)
    
    # Number of interior rows
    mov     %r14, %r10        # r10 = n*8
    shr     $4, %r10          # r10 = n-2 (number of interior rows)
    
    xor     %r8d, %r8d        # row counter i = 0 (relative to interior)
    
.LB_row_loop:
    cmp     %r10, %r8
    jge     .LB_done
    
    # Process interior columns: n-2 doubles
    # rbx points to A[i][1], rcx points to B[i][1]
    # Need to handle up to 4 doubles per vector operation
    
    # Number of interior elements = n-2
    mov     %r14, %r9         # r9 = n*8
    sub     $16, %r9          # r9 = (n-2)*8 bytes = total bytes for interior elements
    
    # Vector count = floor((n-2)/4)
    mov     %r9, %rax
    shr     $5, %rax          # divide by 32 (4 doubles * 8)
    mov     %rax, %rsi        # rsi = vector count
    
    test    %rsi, %rsi
    jz      .LB_scalar
    
    # Process vector chunks
    xor     %rdi, %rdi        # vector index
    
.LB_vec_loop:
    # Load A[i][j..j+3], A[i][j-1..j+2], A[i][j+1..j+4], A[i-1][j..j+3], A[i+1][j..j+3]
    vmovupd (%rbx,%rdi,8), %ymm0      # center
    vmovupd -8(%rbx,%rdi,8), %ymm1    # left
    vmovupd 8(%rbx,%rdi,8), %ymm2     # right
    
    # Get pointer to row above
    mov     %rbx, %rax
    sub     %r14, %rax
    vmovupd (%rax,%rdi,8), %ymm3      # up
    
    # Get pointer to row below
    mov     %rbx, %rax
    add     %r14, %rax
    vmovupd (%rax,%rdi,8), %ymm4      # down
    
    # Sum: (left + right + up + down + center) * 0.2
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0
    
    # Multiply by 0.2
    vbroadcastsd %xmm5, %ymm6
    vmulpd  %ymm6, %ymm0, %ymm0
    
    # Store to B[i][j..j+3]
    vmovupd %ymm0, (%rcx,%rdi,8)
    
    add     $4, %rdi
    dec     %rsi
    jnz     .LB_vec_loop
    
    # Handle remainder
.LB_scalar:
    # Total elements processed = rdi * 4
    # Remaining elements = (n-2) - rdi*4
    mov     %r14, %rax        # n*8
    sub     $16, %rax         # (n-2)*8
    shr     $3, %rax          # n-2
    
    mov     %rax, %rsi        # rsi = n-2
    shl     $2, %rdi          # rdi = rdi*4 (elements processed)
    sub     %rdi, %rsi        # remaining elements
    shr     $2, %rdi          # restore rdi (vector index * 4)
    
    test    %rsi, %rsi
    jz      .LB_next_row
    
    # Process remaining elements one at a time
    mov     %rsi, %r9
    mov     %rdi, %rax
    shl     $3, %rdi          # rdi = byte offset
    
    add     %rdi, %rbx        # rbx points to A[i][j_remaining]
    add     %rdi, %rcx        # rcx points to B[i][j_remaining]
    
    xor     %rdx, %rdx
.LB_scalar_loop:
    movsd   (%rbx,%rdx,8), %xmm0      # center
    movsd   -8(%rbx,%rdx,8), %xmm1    # left
    addsd   %xmm1, %xmm0
    movsd   8(%rbx,%rdx,8), %xmm1     # right
    addsd   %xmm1, %xmm0
    
    # up
    mov     %rbx, %rsi
    sub     %r14, %rsi
    movsd   (%rsi,%rdx,8), %xmm1
    addsd   %xmm1, %xmm0
    
    # down
    mov     %rbx, %rsi
    add     %r14, %rsi
    movsd   (%rsi,%rdx,8), %xmm1
    addsd   %xmm1, %xmm0
    
    mulsd   %xmm5, %xmm0
    movsd   %xmm0, (%rcx,%rdx,8)
    
    inc     %rdx
    cmp     %r9, %rdx
    jl      .LB_scalar_loop
    
    sub     %rdi, %rbx        # restore rbx
    sub     %rdi, %rcx        # restore rcx
    mov     %r9, %rsi         # keep track
    
.LB_next_row:
    # Move to next row
    add     %r14, %rbx        # advance A pointer by row
    add     %r14, %rcx        # advance B pointer by row
    
    inc     %r8               # increment row counter
    jmp     .LB_row_loop
    
.LB_done:

    # --- Update A from B ---
    # Now source is B, destination is A
    lea     (%r12), %rbx      # rbx = B
    add     $8, %rbx          # column 1
    lea     (%r13), %rcx      # rcx = A
    add     $8, %rcx          # column 1
    
    mov     %r14, %r10        # n*8
    shr     $4, %r10          # n-2
    
    xor     %r8d, %r8d        # row counter
    
.LA_row_loop:
    cmp     %r10, %r8
    jge     .LA_done
    
    mov     %r14, %r9
    sub     $16, %r9          # (n-2)*8 bytes
    
    mov     %r9, %rax
    shr     $5, %rax          # vector count
    mov     %rax, %rsi
    
    test    %rsi, %rsi
    jz      .LA_scalar
    
    xor     %rdi, %rdi
    
.LA_vec_loop:
    vmovupd (%rbx,%rdi,8), %ymm0      # center (B)
    vmovupd -8(%rbx,%rdi,8), %ymm1    # left
    vmovupd 8(%rbx,%rdi,8), %ymm2     # right
    
    mov     %rbx, %rax
    sub     %r14, %rax
    vmovupd (%rax,%rdi,8), %ymm3      # up
    
    mov     %rbx, %rax
    add     %r14, %rax
    vmovupd (%rax,%rdi,8), %ymm4      # down
    
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0
    
    vbroadcastsd %xmm5, %ymm6
    vmulpd  %ymm6, %ymm0, %ymm0
    
    vmovupd %ymm0, (%rcx,%rdi,8)
    
    add     $4, %rdi
    dec     %rsi
    jnz     .LA_vec_loop
    
.LA_scalar:
    mov     %r14, %rax
    sub     $16, %rax
    shr     $3, %rax          # n-2
    
    mov     %rax, %rsi
    shl     $2, %rdi
    sub     %rdi, %rsi        # remaining
    shr     $2, %rdi
    
    test    %rsi, %rsi
    jz      .LA_next_row
    
    mov     %rsi, %r9
    mov     %rdi, %rax
    shl     $3, %rdi
    
    add     %rdi, %rbx
    add     %rdi, %rcx
    
    xor     %rdx, %rdx
.LA_scalar_loop:
    movsd   (%rbx,%rdx,8), %xmm0
    movsd   -8(%rbx,%rdx,8), %xmm1
    addsd   %xmm1, %xmm0
    movsd   8(%rbx,%rdx,8), %xmm1
    addsd   %xmm1, %xmm0
    
    mov     %rbx, %rsi
    sub     %r14, %rsi
    movsd   (%rsi,%rdx,8), %xmm1
    addsd   %xmm1, %xmm0
    
    mov     %rbx, %rsi
    add     %r14, %rsi
    movsd   (%rsi,%rdx,8), %xmm1
    addsd   %xmm1, %xmm0
    
    mulsd   %xmm5, %xmm0
    movsd   %xmm0, (%rcx,%rdx,8)
    
    inc     %rdx
    cmp     %r9, %rdx
    jl      .LA_scalar_loop
    
    sub     %rdi, %rbx
    sub     %rdi, %rcx
    
.LA_next_row:
    add     %r14, %rbx
    add     %r14, %rcx
    
    inc     %r8
    jmp     .LA_row_loop
    
.LA_done:

    jmp     .Ltstep_loop

.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size   jacobi2d, .-jacobi2d
