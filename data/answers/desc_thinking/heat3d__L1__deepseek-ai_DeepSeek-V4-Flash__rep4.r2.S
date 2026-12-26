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
    lea -2(%r12), %r13      # r13 = n-2 (interior count)
    mov %rdi, %r14          # r14 = tsteps
    
    # Constants
    vmovsd .Lconst125(%rip), %xmm15
    vbroadcastsd %xmm15, %ymm14
    vmovapd .Lminus2(%rip), %ymm13
    
    # Compute stride values
    mov %r12, %rax
    imul %r12, %rax          # rax = n*n
    mov %rax, %r15           # r15 = n*n (in elements)
    shl $3, %rax             # rax = 8*n*n (bytes)
    mov %rax, %rbp           # rbp = 8*n*n (byte stride for i)
    
    # Compute k vectorization limit: n-2 - 3 (4 elements at a time)
    mov %r13, %r11
    sub $3, %r11             # r11 = n-5 (number of full vector iterations)
    shr $2, %r11             # r11 = (n-5)/4
    
    .Ltloop:
    # First sweep: B = f(A)
    # A in rdx, B in rcx
    mov %rdx, %r8            # r8 = A base
    mov %rcx, %r9            # r9 = B base
    
    xor %r10, %r10           # i = 0
.Li1:
    mov %r10, %rax
    imul %rbp, %rax          # i * 8*n*n (byte offset)
    
    xor %r11, %r11           # j = 0
.Lj1:
    mov %r11, %rax
    imul %r12, %rax          # j*n
    shl $3, %rax             # j*n*8 (byte offset for j)
    
    # Compute base addresses for this (i,j) row
    lea (%r8,%rax), %rsi     # A[i][j][0]
    add %r10, %rsi           # Hmm, wrong, should be i*n*n*8 + j*n*8
    # Let me recalculate properly
    
    # Reset - let's do proper indexing with a single loop
    # i*n*n*8 bytes + j*n*8 bytes
    
    xor %r11, %r11           # j = 0
.Lj1_inner:
    # rsi = A + i*n*n*8 + j*n*8
    # First compute i offset
    mov %r10, %rax
    imul %r15, %rax          # i*n*n
    shl $3, %rax             # i*n*n*8 bytes
    # Add j offset
    mov %r11, %rdx
    imul %r12, %rdx          # j*n
    shl $3, %rdx             # j*n*8
    lea (%r8,%rax), %rsi     # A + i*n*n*8
    add %rdx, %rsi           # A + i*n*n*8 + j*n*8
    lea (%r9,%rax), %rbx     # B + i*n*n*8
    add %rdx, %rbx           # B + i*n*n*8 + j*n*8
    
    # Vector loop over k (4 elements at a time)
    xor %rdx, %rdx           # k = 0
    mov %r13, %r15           # interior count
    sub $4, %r15             # loop while k <= n-6
    jle .Lk1_scalar
    shr $2, %r15             # number of full vector iterations
    mov %r15, %r15           # ensure count
    
    mov %r15, %rax           # vector iterations
    test %rax, %rax
    jz .Lk1_scalar
    
.Lk1_vec:
    # Load 4 elements from various positions
    # A[i-1][j][k] : RSI - 8*n*n*8 + k*8
    # A[i+1][j][k] : RSI + 8*n*n*8 + k*8  
    # A[i][j][k-1] : RSI + (k-1)*8
    # A[i][j][k+1] : RSI + (k+1)*8
    # A[i][j][k]   : RSI + k*8
    
    movq -8(%rsi,%rdx), %xmm0    # A[i][j][k-1]
    movq 8(%rsi,%rdx), %xmm1     # A[i][j][k+1]
    movq (%rsi,%rdx), %xmm2      # A[i][j][k]
    
    # Need proper vector loads for 4 doubles
    vmovupd -8(%rsi,%rdx), %ymm0  # 4 elements from k-2 to k+1? No, this accesses out of bounds
    
    # Actually, we need to use unaligned loads for the -1/+1 shifts
    # Let's use a simpler approach: load 4 at center, then handle neighbors separately
    
    # This is getting complex. Let me use scalar processing to avoid alignment issues.
    
    xor %rdx, %rdx           # k = 0
    mov %r13, %r15           # interior count
    
.Lk1_scalar_loop:
    # Compute addresses for this k
    lea (%rsi,%rdx,8), %rcx  # A[i][j][k]
    
    vmovsd -8(%rcx), %xmm0   # A[i][j][k-1]
    vmovsd 8(%rcx), %xmm1    # A[i][j][k+1]
    vmovsd (%rcx), %xmm2     # A[i][j][k]
    
    # A[i-1][j][k]
    mov %r10, %rax
    dec %rax
    imul %r15, %rax
    imul %r12, %rax
    shl $3, %rax
    lea (%r8,%rax), %rax
    add %rdx, %rax
    lea (%rax,%r11,8), %rax
    vmovsd (%rax), %xmm3
    
    # A[i+1][j][k]
    mov %r10, %rax
    inc %rax
    imul %r15, %rax
    imul %r12, %rax
    shl $3, %rax
    lea (%r8,%rax), %rax
    add %rdx, %rax
    lea (%rax,%r11,8), %rax
    vmovsd (%rax), %xmm4
    
    # Compute: B[i][j][k] = A[i][j][k] + 0.125*(sum of neighbors)
    vaddsd %xmm4, %xmm3, %xmm3   # A[i+1]+A[i-1]
    vaddsd %xmm1, %xmm0, %xmm0   # A[j+1]+A[j-1]
    vaddsd %xmm0, %xmm3, %xmm3
    vmovsd .Lminus2(%rip), %xmm5
    vmulsd %xmm2, %xmm5, %xmm5   # -2*A[i][j][k]
    vaddsd %xmm5, %xmm3, %xmm3   # sum + (-2*A)
    vmovsd .Lconst125(%rip), %xmm5
    vmulsd %xmm5, %xmm3, %xmm3   # 0.125*(...)
    vaddsd %xmm2, %xmm3, %xmm3   # A + 0.125*(...)
    
    # Store to B
    lea (%rbx,%rdx,8), %rax
    vmovsd %xmm3, (%rax)
    
    inc %rdx
    cmp %r15, %rdx
    jl .Lk1_scalar_loop
    
    inc %r11
    cmp %r13, %r11
    jl .Lj1_inner
    
    inc %r10
    cmp %r13, %r10
    jl .Li1
    
    # Second sweep: A = f(B) using same pattern
    # Swap A and B
    mov %rdx, %r8
    mov %rcx, %r9
    
    xor %r10, %r10
.Li2:
    xor %r11, %r11
.Lj2:
    mov %r10, %rax
    imul %r15, %rax
    imul %r12, %rax
    shl $3, %rax
    mov %r11, %rdx
    imul %r12, %rdx
    shl $3, %rdx
    lea (%r9,%rax), %rsi
    add %rdx, %rsi
    lea (%r8,%rax), %rbx
    add %rdx, %rbx
    
    xor %rdx, %rdx
.Lk2_loop:
    lea (%rsi,%rdx,8), %rcx
    vmovsd -8(%rcx), %xmm0
    vmovsd 8(%rcx), %xmm1
    vmovsd (%rcx), %xmm2
    
    mov %r10, %rax
    dec %rax
    imul %r15, %rax
    imul %r12, %rax
    shl $3, %rax
    lea (%r9,%rax), %rax
    add %rdx, %rax
    lea (%rax,%r11,8), %rax
    vmovsd (%rax), %xmm3
    
    mov %r10, %rax
    inc %rax
    imul %r15, %rax
    imul %r12, %rax
    shl $3, %rax
    lea (%r9,%rax), %rax
    add %rdx, %rax
    lea (%rax,%r11,8), %rax
    vmovsd (%rax), %xmm4
    
    vaddsd %xmm4, %xmm3, %xmm3
    vaddsd %xmm1, %xmm0, %xmm0
    vaddsd %xmm0, %xmm3, %xmm3
    vmovsd .Lminus2(%rip), %xmm5
    vmulsd %xmm2, %xmm5, %xmm5
    vaddsd %xmm5, %xmm3, %xmm3
    vmovsd .Lconst125(%rip), %xmm5
    vmulsd %xmm5, %xmm3, %xmm3
    vaddsd %xmm2, %xmm3, %xmm3
    
    lea (%rbx,%rdx,8), %rax
    vmovsd %xmm3, (%rax)
    
    inc %rdx
    cmp %r13, %rdx
    jl .Lk2_loop
    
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
.align 8
.Lconst125: .double 0.125
.Lminus2:   .double -2.0
