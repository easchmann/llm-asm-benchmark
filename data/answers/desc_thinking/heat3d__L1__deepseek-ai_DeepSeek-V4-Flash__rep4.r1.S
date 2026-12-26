.text
.globl heat3d
heat3d:
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rsi, %r12          # r12 = n
    lea -2(%r12), %r13      # r13 = n-2
    mov %rdi, %r14          # r14 = tsteps
    
    # Constants
    vmovsd .Lconst125(%rip), %xmm15
    vbroadcastsd %xmm15, %ymm14
    vmovapd .Lminus2(%rip), %ymm13
    
    # Compute n*n and 8*n*n
    mov %r12, %rax
    imul %r12, %rax          # rax = n*n
    mov %rax, %r15           # r15 = n*n
    shl $3, %rax             # rax = 8*n*n
    mov %rax, %rbp           # rbp = 8*n*n
    
    # Main loop
.Ltloop:
    mov %rdx, %r8            # r8 = A (source for first sweep)
    mov %rcx, %r9            # r9 = B (dest for first sweep)
    
    # First sweep: B = f(A)
    xor %r10, %r10           # i = 0
.Li1:
    mov %r10, %rax
    imul %r12, %rax          # i*n
    shl $3, %rax             # i*n*8
    mov %r8, %rsi
    add %rax, %rsi           # rsi = A + i*n*8
    mov %r9, %rbx
    add %rax, %rbx           # rbx = B + i*n*8
    
    xor %r11, %r11           # j = 0
.Lj1:
    mov %r11, %rax
    imul %r12, %rax          # j*n
    shl $3, %rax             # j*n*8
    
    xor %rdx, %rdx           # k = 0
.Lk1:
    # Compute A[i][j][k] address
    lea (%rsi,%rax), %rcx    # A + (i*n + j)*8
    add %rdx, %rcx           # + k*8
    
    # Neighbors
    lea -8(%rcx), %rdi       # A[i][j][k-1]
    lea 8(%rcx), %rbp        # A[i][j][k+1]
    lea (%rcx,%r15,8), %r8   # A[i+1][j][k]
    lea -8(%rcx), %r9        # A[i-1][j][k]  (using r9 temporarily)
    lea 8(%r9), %rcx         # A[i][j][k]  (restore center)
    
    vmovupd (%r9), %ymm0     # A[i-1][j][k]
    vmovupd (%r8), %ymm1     # A[i+1][j][k]
    vmovupd (%rdi), %ymm2    # A[i][j][k-1]
    vmovupd (%rbp), %ymm3    # A[i][j][k+1]
    vmovupd (%rcx), %ymm4    # A[i][j][k]
    
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm3, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    vmulpd %ymm4, %ymm13, %ymm2
    vaddpd %ymm0, %ymm2, %ymm0
    vmulpd %ymm14, %ymm0, %ymm0
    vaddpd %ymm4, %ymm0, %ymm0
    
    # Store to B[i][j][k]
    lea (%rbx,%rax), %rcx
    add %rdx, %rcx
    vmovupd %ymm0, (%rcx)
    
    add $32, %rdx
    cmp %r13, %rdx
    jl .Lk1
    
    inc %r11
    cmp %r13, %r11
    jl .Lj1
    
    inc %r10
    cmp %r13, %r10
    jl .Li1
    
    # Second sweep: A = f(B)
    # r8 = A, r9 = B (restore)
    mov %rdx, %r8
    mov %rcx, %r9
    
    xor %r10, %r10
.Li2:
    mov %r10, %rax
    imul %r12, %rax
    shl $3, %rax
    mov %r9, %rsi
    add %rax, %rsi           # rsi = B + i*n*8
    mov %r8, %rbx
    add %rax, %rbx           # rbx = A + i*n*8
    
    xor %r11, %r11
.Lj2:
    mov %r11, %rax
    imul %r12, %rax
    shl $3, %rax
    
    xor %rdx, %rdx
.Lk2:
    lea (%rsi,%rax), %rcx
    add %rdx, %rcx
    
    lea -8(%rcx), %rdi
    lea 8(%rcx), %rbp
    lea (%rcx,%r15,8), %r8
    lea -8(%rcx), %r9
    lea 8(%r9), %rcx
    
    vmovupd (%r9), %ymm0
    vmovupd (%r8), %ymm1
    vmovupd (%rdi), %ymm2
    vmovupd (%rbp), %ymm3
    vmovupd (%rcx), %ymm4
    
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm3, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    vmulpd %ymm4, %ymm13, %ymm2
    vaddpd %ymm0, %ymm2, %ymm0
    vmulpd %ymm14, %ymm0, %ymm0
    vaddpd %ymm4, %ymm0, %ymm0
    
    lea (%rbx,%rax), %rcx
    add %rdx, %rcx
    vmovupd %ymm0, (%rcx)
    
    add $32, %rdx
    cmp %r13, %rdx
    jl .Lk2
    
    inc %r11
    cmp %r13, %r11
    jl .Lj2
    
    inc %r10
    cmp %r13, %r10
    jl .Li2
    
    dec %r14
    jnz .Ltloop
    
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

.section .rodata
.align 16
.Lconst125: .double 0.125
.Lminus2:   .double -2.0
