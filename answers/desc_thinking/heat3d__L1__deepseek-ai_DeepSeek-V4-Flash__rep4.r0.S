.text
.globl heat3d
heat3d:
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    
    # Save callee-saved registers
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub $8, %rsp            # align stack (not strictly needed but safe)
    
    mov %rsi, %r12          # r12 = n
    lea -2(%r12), %r13      # r13 = n-2 (number of interior points per dim)
    mov %rdi, %r14          # r14 = tsteps
    
    # Precompute useful constants
    vmovsd .Lconst125(%rip), %xmm15   # 0.125
    vbroadcastsd %xmm15, %ymm14       # ymm14 = 0.125 repeated
    vmovapd .Lminus2(%rip), %ymm13    # ymm13 = -2.0
    
    # Compute offsets for strides
    mov %r12, %rax
    imul %r12, %rax          # rax = n*n
    mov %rax, %r15           # r15 = n*n
    lea (%r15,%r15,2), %rbp  # rbp = 3*n*n   (for z shift)
    
    # Outer loop over tsteps
.Ltloop:
    mov %rdx, %r8            # r8 = A pointer
    mov %rcx, %r9            # r9 = B pointer
    
    # --- First sweep: compute B from A ---
    # for i in 0..n-3 (interior)
    xor %r10, %r10           # i = 0
.Li_loop1:
    mov %r12, %rax
    imul %r10, %rax          # rax = i*n
    shl $3, %rax             # rax *= 8 (double)
    lea (%rdx,%rax), %r11    # r11 = A + i*n*8
    lea (%rcx,%rax), %rbx    # rbx = B + i*n*8
    
    # for j in 0..n-3
    xor %rax, %rax           # j = 0
.Lj_loop1:
    mov %rax, %rcx
    imul %r12, %rcx          # rcx = j*n
    shl $3, %rcx             # rcx *= 8
    
    # k from 0 to n-3, stepping by 4 (since AVX2 loads 4 doubles)
    xor %rdx, %rdx           # k = 0
.Lk_loop1:
    # Calculate addresses for current (i,j,k) and neighbors
    lea (%r11,%rcx), %rsi    # base = A + (i*n + j)*n*8   + k*8? We'll add k*8 later
    add %rdx, %rsi           # rsi = A + ((i*n)+j)*n*8 + k*8
    
    lea -8(%rsi), %rdi       # A[i][j][k-1]
    lea 8(%rsi), %rbp        # A[i][j][k+1]
    lea (%rsi,%r15,8), %rax  # A[i+1][j][k]  (offset +n*n*8)
    sub %r15, %rsi           # A[i-1][j][k]  (temporarily reuse rsi)
    
    # Let's set: rsi = A[i-1], rax = A[i+1], rdi = A[k-1], rbp = A[k+1]
    # and compute the stencil
    vmovupd (%rsi), %ymm0        # A[i-1][j][k] (  four k's)
    vmovupd (rax), %ymm1         # A[i+1][j][k]
    vmovupd (%rdi), %ymm2        # A[i][j][k-1]
    vmovupd (%rbp), %ymm3        # A[i][j][k+1]
    
    # A[i][j][k] itself: need to reconstruct pointer
    lea 8(%rdi), %rsi           # rsi = A[i][j][k] (since rdi was A[k-1])
    vmovupd (%rsi), %ymm4        # A[i][j][k]
    
    vaddpd %ymm1, %ymm0, %ymm0    # a[i-1] + a[i+1]
    vaddpd %ymm2, %ymm3, %ymm1    # a[k-1] + a[k+1]
    vaddpd %ymm1, %ymm0, %ymm0    # sum of all neighbors
    vmulpd %ymm4, %ymm13, %ymm2   # -2 * A[i][j][k]
    vaddpd %ymm0, %ymm2, %ymm0    # neighbor_sum - 2*center
    vmulpd %ymm14, %ymm0, %ymm0   # * 0.125
    vaddpd %ymm4, %ymm0, %ymm0    # + A[i][j][k]
    
    # Write to B: B[i][j][k] at rbx + rcx + rdx
    lea (%rbx,%rcx), %rax
    add %rdx, %rax
    vmovupd %ymm0, (%rax)
    
    add $32, %rdx               # advance k by 4 doubles
    cmp %r13, %rdx
    jl .Lk_loop1
    
    inc %rax
    inc %rcx
    cmp %r13, %rax
    jl .Lj_loop1
    
    inc %r10
    cmp %r13, %r10
    jl .Li_loop1
    
    # --- Swap A and B pointers for second sweep ---
    mov %rdx, %rax
    mov %rcx, %rdx
    mov %rax, %rcx
    
    # --- Second sweep: compute A from B ---
    xor %r10, %r10           # i = 0
.Li_loop2:
    mov %r12, %rax
    imul %r10, %rax
    shl $3, %rax
    lea (%rdx,%rax), %r11    # r11 = B + i*n*8
    lea (%rcx,%rax), %rbx    # rbx = A + i*n*8
    
    xor %rax, %rax           # j = 0
.Lj_loop2:
    mov %rax, %rcx
    imul %r12, %rcx
    shl $3, %rcx
    
    xor %rdx, %rdx
.Lk_loop2:
    lea (%r11,%rcx), %rsi
    add %rdx, %rsi
    lea -8(%rsi), %rdi
    lea 8(%rsi), %rbp
    lea (%rsi,%r15,8), %rax
    sub %r15, %rsi
    
    vmovupd (%rsi), %ymm0
    vmovupd (rax), %ymm1
    vmovupd (%rdi), %ymm2
    vmovupd (%rbp), %ymm3
    lea 8(%rdi), %rsi
    vmovupd (%rsi), %ymm4
    
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm3, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    vmulpd %ymm4, %ymm13, %ymm2
    vaddpd %ymm0, %ymm2, %ymm0
    vmulpd %ymm14, %ymm0, %ymm0
    vaddpd %ymm4, %ymm0, %ymm0
    
    lea (%rbx,%rcx), %rax
    add %rdx, %rax
    vmovupd %ymm0, (%rax)
    
    add $32, %rdx
    cmp %r13, %rdx
    jl .Lk_loop2
    
    inc %rax
    inc %rcx
    cmp %r13, %rax
    jl .Lj_loop2
    
    inc %r10
    cmp %r13, %r10
    jl .Li_loop2
    
    dec %r14
    jnz .Ltloop
    
    add $8, %rsp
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
