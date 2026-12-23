.text
.globl gemver
.type gemver, @function
gemver:
    # Arguments:
    # rdi = n, xmm0 = alpha, xmm1 = beta
    # rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2
    # stack: w, x, y, z

    pushq   %rbp
    movq    %rsp, %rbp
    # Align stack to 16 bytes
    andq    $-16, %rsp
    
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load stack arguments
    movq    16(%rbp), %r10      # r10 = w
    movq    24(%rbp), %r11      # r11 = x
    movq    32(%rbp), %r12      # r12 = y
    movq    40(%rbp), %r13      # r13 = z

    # Store n and other pointers
    movq    %rdi, %rbx          # rbx = n
    movq    %rsi, %rax          # rax = A (original base)
    
    # Save pointers to locals not in registers
    # We need: n, alpha, beta, A, u1, v1, u2, v2, w, x, y, z
    # rax=A, rdx=u1, rcx=v1, r8=u2, r9=v2
    # r10=w, r11=x, r12=y, r13=z
    # rbx=n
    # Let's save alpha/beta and v2 base later if needed.
    # Actually we need to u2/v2 later for loops.
    # Let's push r9 (v2) and r8 (u2) to stack if we run out of regs?
    # We have r14, r15.
    # r14 = alpha (approx) -> We need to vold alpha/beta in xmm registers or stack.
    
    # Save alpha and beta to stack (local variables)
    subq    $64, %rsp
    movsd   %xmm0, (%rsp)       # [rsp] = alpha
    movsd   %xmm1, 8(%rsp)      # [rsp+8] = beta
    movq    %rax, 16(%rsp)      # [rsp+16] = A
    movq    %r8, 24(%rsp)       # [rsp+24] = u2
    movq    %r9, 32(%rsp)       # [rsp+32] = v2
    # Keep w, x, y, z in regs if possible?
    # But we need rax for A.
    # Let's use r15 for loop counters.
    
    # Processing Phase 1: Update A
    # A[i*n + j] += u1[i] * v1[j] + u2[i] * v2[j]
    
    # Pointers
    # r14 = row index i
    xorq    %r14, %r14          # i = 0

.Lloop1_i:
    cmpq    %rbx, %r14
    jge     .Lend_loop1

    # Calculate row offset: i * n
    imulq   %rbx, %r15          # r15 = i * n  (Wait, let's use r15 for temp)
    # Row pointer in A: rax + i*n*8
    movq    %rbx, %r15
    imulq   %r14, %r15          # r15 = i * n
    
    # Load scalars
    movsd   (%rdx, %r14, 8), %xmm8      # u1[i]
    movq    24(%rsp), %rsi              # rsi = u2
    movsd   (%rsi, %r14, 8), %xmm9      # u2[i]
    
    # Pointers for row of A
    leaq    (%rax, %r15, 8), %rdi       # rdi = &A[i*n]
    
    # Run inner loop for j
    xorq    %r15, %r15                  # j = 0
    
    # Check for vectorized alignment (split loop)
    # Let's assume standard unaligned loads if needed, or scalar.
    # Since requirements allow AVX2, let's do 4 doubles at a time.
    
    # Construct vectors
    # We need to broadcast u1[i] and u2[i] to ymm registers
    vbroadcastsd %xmm8, %ymm8           # ymm8 = u1[i]
    vbroadcastsd %xmm9, %ymm9           # ymm9 = u2[i]
    
    # Calculate limit for vector loop
    movq    %rbx, %rcx
    andq    $-4, %rcx                   # limit = n & ~3
    
.Linner1_vec:
    cmpq    %rcx, %r15
    jge     .Linner1_scalar
    
    # Load v1[j..j+3]
    vmovupd (%rcx_vec_ptr, ... wait, arg is const double *v1)
    # v1 is in rdx
    # v2 is in 32(%rsp)
    movq    32(%rsp), %rsi              # rsi = v2
    
    vmovupd (%rdx, %r15, 8), %ymm10     # v1 vec
    vmovupd (%rsi, %r15, 8), %ymm11     # v2 vec
    
    # Multiply
    vmulpd  %ymm8, %ymm10, %ymm10       # u1 * v1
    vmulpd  %ymm9, %ymm11, %ymm11       # u2 * v2
    
    # Add
    vaddpd  %ymm11, %ymm10, %ymm10
    
    # Load A
    vaddpd  (%rdi, %r15, 8), %ymm10, %ymm12
    vmovupd %ymm12, (%rdi, %r15, 8)
    
    addq    $4, %r15
    jmp     .Linner1_vec

.Linner1_scalar:
    cmpq    %rbx, %r15
    jge     .Lend_loop1_i

    movsd   (%rdx, %r15, 8), %xmm10     # v1[j]
    movq    32(%rsp), %rsi              # rsi = v2
    movsd   (%rsi, %r15, 8), %xmm11     # v2[j]
    
    mulsd   %xmm8, %xmm10               # u1[i]*v1[j]
    mulsd   %xmm9, %xmm11               # u2[i]*v2[j]
    addsd   %xmm11, %xmm10
    
    addsd   (%rdi, %r15, 8), %xmm10
    movsd   %xmm10, (%rdi, %r15, 8)
    
    incq    %r15
    jmp     .Linner1_scalar

.Lend_loop1_i:
    incq    %r14
    jmp     .Lloop1_i
    
.Lend_loop1:
    # Phase 2: x[j] += beta * A[i*n + j] * y[i] + z[j]
    # Loop i outer, j inner. A is row-major.
    # We need x and z. x is r11, z is r13.
    # y is r12.
    
    # Load beta
    movsd   8(%rsp), %xmm7              # xmm7 = beta
    
    xorq    %r14, %r14                  # i = 0

.Lloop2_i:
    cmpq    %rbx, %r14
    jge     .Lend_loop2

    # Load y[i]
    movsd   (%r12, %r14, 8), %xmm8
    mulsd   %xmm7, %xmm8                # t = beta * y[i]
    
    # Vector broadcast t
    vbroadcastsd %xmm8, %ymm8
    
    # Row pointer &A[i*n]
    movq    %r14, %r15
    imulq   %rbx, %r15                  # offset = i*n
    leaq    (%rax, %r15, 8), %rdi       # rdi = &A[i*n]
    
    xorq    %r15, %r15                  # j = 0
    movq    %rbx, %rcx
    andq    $-4, %rcx                   # vec limit
    
.Linner2_vec:
    cmpq    %rcx, %r15
    jge     .Linner2_scalar

    vmovupd (%rdi, %r15, 8), %ymm10     # A row slice
    vmulpd  %ymm8, %ymm10, %ymm10       # val = A * t
    vaddpd  (%r11, %r15, 8), %ymm10, %ymm10 # val += x[j]
    vmovupd %ymm10, (%r11, %r15, 8)
    
    addq    $4, %r15
    jmp     .Linner2_vec

.Linner2_scalar:
    cmpq    %rbx, %r15
    jge     .Lend_loop2_i

    movsd   (%rdi, %r15, 8), %xmm10
    mulsd   %xmm8, %xmm10
    addsd   (%r11, %r15, 8), %xmm10
    movsd   %xmm10, (%r11, %r15, 8)
    
    incq    %r15
    jmp     .Linner2_scalar

.Lend_loop2_i:
    incq    %r14
    jmp     .Lloop2_i
    
.Lend_loop2:
    # Add z to x
    # x[j] += z[j]
    xorq    %r15, %r15
    movq    %rbx, %rcx
    andq    $-4, %rcx

.Lloop2z_vec:
    cmpq    %rcx, %r15
    jge     .Lloop2z_scalar
    
    vmovupd (%r11, %r15, 8), %ymm10
    vaddpd  (%r13, %r15, 8), %ymm10, %ymm10
    vmovupd %ymm10, (%r11, %r15, 8)
    
    addq    $4, %r15
    jmp     .Lloop2z_vec

.Lloop2z_scalar:
    cmpq    %rbx, %r15
    jge     .Lend_loop2z

    movsd   (%r11, %r15, 8), %xmm10
    addsd   (%r13, %r15, 8), %xmm10
    movsd   %xmm10, (%r11, %r15, 8)
    
    incq    %r15
    jmp     .Lloop2z_scalar
    
.Lend_loop2z:
    # Phase 3: w[i] += alpha * sum(A[i*n + j] * x[j])
    # Load alpha
    movsd   (%rsp), %xmm7               # xmm7 = alpha
    
    xorq    %r14, %r14                  # i = 0

.Lloop3_i:
    cmpq    %rbx, %r14
    jge     .Lend_loop3
    
    # Row pointer &A[i*n]
    movq    %r14, %r15
    imulq   %rbx, %r15
    leaq    (%rax, %r15, 8), %rdi       # rdi = &A[i*n]
    
    # Accumulate sum
    vxorpd  %ymm9, %ymm9, %ymm9         # sum_ymm
    xorpd   %xmm8, %xmm8                # sum_xmm (remainder)
    
    xorq    %r15, %r15                  # j = 0
    movq    %rbx, %rcx
    andq    $-4, %rcx
    
.Linner3_vec:
    cmpq    %rcx, %r15
    jge     .Linner3_scalar
    
    vmovupd (%rdi, %r15, 8), %ymm10     # A slice
    vmovupd (%r11, %r15, 8), %ymm11     # x slice
    vmulpd  %ymm11, %ymm10, %ymm10
    vaddpd  %ymm10, %ymm9, %ymm9
    
    addq    $4, %r15
    jmp     .Linner3_vec

.Linner3_scalar:
    cmpq    %rbx, %r15
    jge     .Linner3_reduce

    movsd   (%rdi, %r15, 8), %xmm10
    mulsd   (%r11, %r15, 8), %xmm10
    addsd   %xmm10, %xmm8
    
    incq    %r15
    jmp     .Linner3_scalar

.Linner3_reduce:
    # Horizontal sum of ymm9
    vextractf128 $1, %ymm9, %xmm10
    vaddpd   %xmm10, %xmm9, %xmm9
    
    # Shuffle/Sum
    vhaddpd %xmm9, %xmm9, %xmm9         # xmm9 = [sum_high+low, sum_high+low, ...]
    addsd   %xmm8, %xmm9                # Add scalar remainder
    
    # Multiply by alpha
    mulsd   %xmm7, %xmm9
    
    # Add to w[i]
    addsd   (%r10, %r14, 8), %xmm9
    movsd   %xmm9, (%r10, %r14, 8)
    
    incq    %r14
    jmp     .Lloop3_i

.Lend_loop3:
    # Cleanup
    vzeroupper
    addq    $64, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    movq    %rbp, %rsp
    popq    %rbp
    ret
.size gemver, .-gemver
