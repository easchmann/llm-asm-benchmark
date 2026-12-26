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
    
    # Compute n-2 (number of interior rows/cols)
    mov     %r14, %r10
    sub     $2, %r10          # r10 = n-2
    
    # Compute row byte stride: n * 8
    mov     %r14, %rax
    shl     $3, %rax          # rax = n*8 = row stride in bytes
    mov     %rax, %r14        # r14 = row stride bytes
    
    # Load 0.2 into xmm5
    mov     $0x3FC999999999999A, %rax
    movq    %rax, %xmm5       # xmm5 = 0.2
    
    # Loop over tsteps
.Ltstep_loop:
    test    %r15, %r15
    jz      .Ldone
    dec     %r15
    
    # --- Update B from A ---
    # Setup pointers: source A, dest B
    # For interior rows 1..n-2, skip first row
    mov     %r13, %rbx        # rbx = A
    mov     %r12, %rcx        # rcx = B
    add     %r14, %rbx        # skip row 0
    add     %r14, %rcx        # skip row 0
    
    # Process interior rows
    xor     %r8d, %r8d        # row counter = 0 (relative to interior)
    
.LB_row_loop:
    cmp     %r10, %r8
    jge     .LB_done
    
    # Process interior columns for this row
    # rbx points to A[i+1][0], we need to skip to column 1
    # A[i+1][1] is at rbx + 8
    
    # Vectorized processing: handle 4 doubles at a time
    # Number of vector iterations = (n-2) / 4
    mov     %r10, %rsi        # rsi = n-2
    shr     $2, %rsi          # rsi = (n-2)/4 vector iterations
    
    # Process vectors
    xor     %rdi, %rdi        # vector index
    
.LB_vec_loop:
    test    %rsi, %rsi
    jz      .LB_scalar
    
    # Load center A[i+1][j+1..j+4] (j = rdi*4)
    lea     (%rbx,%rdi,8), %rax
    add     $8, %rax          # +8 to reach column 1
    vmovupd (%rax), %ymm0      # center
    
    # Left neighbours
    vmovupd -8(%rax), %ymm1    # left
    
    # Right neighbours
    vmovupd 8(%rax), %ymm2     # right
    
    # Up neighbours: A[i][j+1..j+4]
    mov     %rax, %r9
    sub     %r14, %r9          # row above
    vmovupd (%r9), %ymm3      # up
    
    # Down neighbours: A[i+2][j+1..j+4]
    mov     %rax, %r9
    add     %r14, %r9          # row below
    vmovupd (%r9), %ymm4      # down
    
    # Sum all 5
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0
    
    # Multiply by 0.2
    vbroadcastsd %xmm5, %ymm6
    vmulpd  %ymm6, %ymm0, %ymm0
    
    # Store to B[i+1][j+1..j+4]
    lea     (%rcx,%rdi,8), %rax
    add     $8, %rax
    vmovupd %ymm0, (%rax)
    
    inc     %rdi
    dec     %rsi
    jmp     .LB_vec_loop
    
.LB_scalar:
    # Handle remainder: (n-2) % 4 elements
    mov     %r10, %rsi        # rsi = n-2
    and     $3, %rsi          # remainder
    test    %rsi, %rsi
    jz      .LB_next_row
    
    # Process remainder scalar
    mov     %rsi, %r9         # r9 = remainder count
    # rbx points to A[i+1][0], rdi = number of vectors processed
    # Start column = rdi*4 + 1
    mov     %rdi, %rax
    shl     $3, %rax          # byte offset for vector elements
    lea     (%rbx,%rax), %rsi # rsi = A[i+1][vector_start]
    add     $8, %rsi          # +8 for column 1
    
    lea     (%rcx,%rax), %rcx # B[i+1][vector_start]
    add     $8, %rcx          # +8 for column 1
    
    xor     %rdx, %rdx        # scalar index
    
.LB_scalar_loop:
    cmp     %r9, %rdx
    jge     .LB_scalar_done
    
    # A[i+1][col]
    movsd   (%rsi,%rdx,8), %xmm0    # center
    movsd   -8(%rsi,%rdx,8), %xmm1  # left
    addsd   %xmm1, %xmm0
    movsd   8(%rsi,%rdx,8), %xmm1   # right
    addsd   %xmm1, %xmm0
    
    # Up
    mov     %rsi, %r11
    sub     %r14, %r11
    movsd   (%r11,%rdx,8), %xmm1
    addsd   %xmm1, %xmm0
    
    # Down
    mov     %rsi, %r11
    add     %r14, %r11
    movsd   (%r11,%rdx,8), %xmm1
    addsd   %xmm1, %xmm0
    
    mulsd   %xmm5, %xmm0
    movsd   %xmm0, (%rcx,%rdx,8)
    
    inc     %rdx
    jmp     .LB_scalar_loop
    
.LB_scalar_done:
    # Restore pointers for next row (rcx was modified)
    # Actually we need to recompute for next row
    # rbx stays pointing to A[i+1][0], we'll advance row by stride
    
.LB_next_row:
    add     %r14, %rbx        # advance to next row
    add     %r14, %rcx        # advance to next row
    inc     %r8               # increment row counter
    jmp     .LB_row_loop
    
.LB_done:

    # --- Update A from B ---
    # Same logic, swap source/dest
    mov     %r12, %rbx        # rbx = B (source)
    mov     %r13, %rcx        # rcx = A (dest)
    add     %r14, %rbx        # skip row 0
    add     %r14, %rcx        # skip row 0
    
    xor     %r8d, %r8d        # row counter
    
.LA_row_loop:
    cmp     %r10, %r8
    jge     .LA_done
    
    # Process interior columns
    mov     %r10, %rsi        # n-2
    shr     $2, %rsi          # vector count
    xor     %rdi, %rdi        # vector index
    
.LA_vec_loop:
    test    %rsi, %rsi
    jz      .LA_scalar
    
    lea     (%rbx,%rdi,8), %rax
    add     $8, %rax
    vmovupd (%rax), %ymm0      # center
    
    vmovupd -8(%rax), %ymm1    # left
    vmovupd 8(%rax), %ymm2     # right
    
    mov     %rax, %r9
    sub     %r14, %r9
    vmovupd (%r9), %ymm3      # up
    
    mov     %rax, %r9
    add     %r14, %r9
    vmovupd (%r9), %ymm4      # down
    
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0
    
    vbroadcastsd %xmm5, %ymm6
    vmulpd  %ymm6, %ymm0, %ymm0
    
    lea     (%rcx,%rdi,8), %rax
    add     $8, %rax
    vmovupd %ymm0, (%rax)
    
    inc     %rdi
    dec     %rsi
    jmp     .LA_vec_loop
    
.LA_scalar:
    mov     %r10, %rsi
    and     $3, %rsi          # remainder
    test    %rsi, %rsi
    jz      .LA_next_row
    
    mov     %rsi, %r9
    mov     %rdi, %rax
    shl     $3, %rax
    lea     (%rbx,%rax), %rsi
    add     $8, %rsi
    
    lea     (%rcx,%rax), %rcx
    add     $8, %rcx
    
    xor     %rdx, %rdx
.LA_scalar_loop:
    cmp     %r9, %rdx
    jge     .LA_scalar_done
    
    movsd   (%rsi,%rdx,8), %xmm0
    movsd   -8(%rsi,%rdx,8), %xmm1
    addsd   %xmm1, %xmm0
    movsd   8(%rsi,%rdx,8), %xmm1
    addsd   %xmm1, %xmm0
    
    mov     %rsi, %r11
    sub     %r14, %r11
    movsd   (%r11,%rdx,8), %xmm1
    addsd   %xmm1, %xmm0
    
    mov     %rsi, %r11
    add     %r14, %r11
    movsd   (%r11,%rdx,8), %xmm1
    addsd   %xmm1, %xmm0
    
    mulsd   %xmm5, %xmm0
    movsd   %xmm0, (%rcx,%rdx,8)
    
    inc     %rdx
    jmp     .LA_scalar_loop
    
.LA_scalar_done:
    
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
