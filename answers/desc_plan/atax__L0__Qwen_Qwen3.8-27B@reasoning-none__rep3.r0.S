    .text
    .globl atax
    .p2align 4
atax:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx
    subq    $32, %rsp
    
    # Arguments:
    # %rdi = m
    # %rsi = n
    # %rdx = A
    # %rcx = x
    # %r8 = y
    # %r9 = tmp
    
    # Move to callee-saved/scratch registers
    movq    %rdi, %rbx        # %rbx = m (outer loop counter)
    movq    %rsi, %r12        # %r12 = n
    movq    %rdx, %r13        # %r13 = A
    movq    %rcx, %r14        # %r14 = x
    movq    %r8,  %r15        # %r15 = y
    # %r9 is tmp, but we might overwrite it? No, we'll use a local or keep it.
    # Let's store tmp pointer in a register we manage.
    # We used %r15 for y. Let's use %r11 for tmp? %r11 is volatile.
    # Let's keep %r9 as tmp for now, but we need to be careful if we clobber it.
    # We have 5 pushed registers.
    # Let's use:
    # %rbx: i
    # %r12: n
    # %r13: A
    # %r14: x
    # %r15: y
    # %r11: tmp (volatile, so no need to save, but we can use it)
    # %r10: j (volatile)
    # %r11: tmp pointer
    
    movq    %r9, %r11         # %r11 = tmp
    
    # Check if m == 0 or n == 0? Problem says m, n >= 1.
    
    # --- Initialization: y[j] = 0.0 for j=0..n-1 ---
    # Vectorize this if possible.
    movq    %r12, %r10        # %r10 = n (counter for init loop)
    movq    $0, %rax          # %rax = 0
    leaq    (%r15, %rax, 8), %rax # %rax = y (current pointer)
    # Wait, leaq is better.
    leaq    (%r15), %rax      # %rax = y
    
    # Check if we can use AVX for zeroing
    # We need to handle n % 4
    # Let's do a simple loop with vector stores for 4 elements, then scalar tail.
    # But we need to be careful with n.
    
    # Zero out y
    # If n >= 4, do vector zeroing
    cmpq    $4, %r12
    jl      .Lzero_scalar_start
    
    # Vector zeroing
    # Prepare a zero vector in %ymm0
    vpcmpeqd %xmm0, %xmm0, %xmm0
    vpxorq   %ymm0, %ymm0, %ymm0  # %ymm0 = 0.0 (4 lanes)
    
.Lzero_vec_loop:
    cmpq    $4, %r10
    jl      .Lzero_vec_end
    vmovupd %ymm0, (%rax)
    addq    $4, %rax        # rax += 4 * 8? No, rax is byte pointer.
    # Wait, rax holds address. If we store 4 doubles, we add 32 bytes.
    addq    $32, %rax       # Corrected: add 4*8
    subq    $4, %r10
    jmp     .Lzero_vec_loop

.Lzero_vec_end:
    # r10 holds remaining count (0, 1, 2, or 3)
    # rax points to the start of the remaining elements
    
.Lzero_scalar_start:
    # Handle remaining elements if we jumped here, or tail of vector loop
    # If we came from vector loop, r10 is < 4.
    # If we jumped directly, r10 is n.
    # We need a way to distinguish? 
    # Actually, if n < 4, we skip vector loop and go to scalar start.
    # If n >= 4, we do vector loop until r10 < 4, then fall through to scalar part.
    # So in .Lzero_scalar_start, r10 is the number of remaining elements to zero.
    
    cmpq    $0, %r10
    je      .Lzero_done
    # Zero remaining elements
.Lzero_scalar_loop:
    movq    $0, (%rax)
    addq    $8, %rax
    subq    $1, %r10
    cmpq    $0, %r10
    jne     .Lzero_scalar_loop

.Lzero_done:
    # r10 is 0. rax points to end of y.
    # Now we need to reset pointers for the main loops.
    # y is zeroed.
    # Reset %r15? No, %r15 is still y base.
    # Reset pointers for A, x, y for the outer loop.
    
    # --- Outer Loop: i = 0 to m-1 ---
    # %rbx is the counter i. Initialize to 0.
    movq    $0, %rbx        # i = 0
    
.Louter_loop:
    cmpq    %rbx, %r11      # Wait, %r11 is tmp. We need to compare with m.
    # I stored m in %rbx. So compare i (%rbx) with m?
    # No, %rbx IS i. I need to store m somewhere else or use a different counter.
    # Let's restart register allocation to be clearer.
    
    # Let's redo the setup.
    # I'm inside the function now. Let's go back to the start and fix the plan in the code.
    # I will rewrite the whole function body to be clean.

    .previous # This comment is just to mark my thinking break. I'll write the actual code block below.

# Actual Code Implementation:
    .text
    .globl atax
    .p2align 4
atax:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx
    subq    $32, %rsp
    
    # Save arguments to local registers
    movq    %rdi, %r12      # r12 = m
    movq    %rsi, %r13      # r13 = n
    movq    %rdx, %r14      # r14 = A
    movq    %rcx, %r15      # r15 = x
    movq    %r8,  %rbx      # rbx = y
    movq    %r9,  %r11      # r11 = tmp (volatile)
    
    # --- Step 1: Zero out y ---
    # y has n elements.
    movq    %r13, %r10      # r10 = n
    leaq    (%rbx), %r8     # r8 = y pointer (using r8 as temp pointer for y)
    # Check for vector zeroing
    cmpq    $4, %r10
    jl      .Lzero_y_scalar
    vpcmpeqd %xmm0, %xmm0, %xmm0
    vpxorq   %ymm0, %ymm0, %ymm0
    
.Lzero_y_vec:
    cmpq    $4, %r10
    jl      .Lzero_y_vec_end
    vmovupd %ymm0, (%r8)
    addq    $32, %r8
    subq    $4, %r10
    jmp     .Lzero_y_vec

.Lzero_y_vec_end:
.Lzero_y_scalar:
    cmpq    $0, %r10
    je      .Lzero_y_done
    xorq    %rax, %rax
.Lzero_y_scalar_loop:
    movq    %rax, (%r8)
    addq    $8, %r8
    subq    $1, %r10
    cmpq    $0, %r10
    jne     .Lzero_y_scalar_loop

.Lzero_y_done:
    # --- Outer Loop: i = 0 to m-1 ---
    xorq    %rax, %rax      # rax = i
    cmpq    $0, %r12
    je      .Lepilogue
    
.Louter_loop:
    # Calculate base pointers for this row i
    # A_row = A + i * n
    # tmp_i = tmp + i
    
    # i * n
    movq    %rax, %rcx
    imulq   %r13, %rcx      # rcx = i * n
    # A_row address
    leaq    (%r14, %rcx, 8), %r8  # r8 = A + i*n
    # tmp_i address
    leaq    (%r11, %rax, 8), %r9  # r9 = tmp + i
    
    # --- Inner Loop 1: Dot Product ---
    # tmp[i] = sum_{j=0}^{n-1} A[i*n+j] * x[j]
    # Reset accumulator
    vpxorq  %ymm0, %ymm0, %ymm0   # ymm0 = 0.0
    
    # Pointers for dot product
    leaq    (%r14, %rcx, 8), %r10 # r10 = A_row (start)
    leaq    (%r15), %r11          # r11 = x (start) -- Wait, r11 was tmp. Conflict.
    # Let's use different registers for pointers.
    # r10: A_row ptr
    # r11: x ptr (but r11 was used for tmp base. We used r9 for tmp_i. So r11 is free? No, r11 is volatile, but we set it to tmp. We can reuse it if we save it or use another reg).
    # Let's use:
    # r10: A_row
    # r11: x
    # r12: m (kept)
    # r13: n (kept)
    # r14: A (kept)
    # r15: x (kept)
    # rbx: y (kept)
    # rax: i
    # rcx: i*n (kept from above)
    # r8:  A_row (current)
    # r9:  tmp_i (current)
    # r11: x (current) -- Reusing r11. We don't need tmp base anymore, we have tmp_i in r9.
    
    leaq    (%r15), %r11    # r11 = x
    
    # Loop count: n
    movq    %r13, %r10      # r10 = n (counter)
    leaq    (%r14, %rcx, 8), %r8 # r8 = A_row start
    
    # Vector dot product
    # Need at least 4 elements for vector loop
    cmpq    $4, %r10
    jl      .Ldot_scalar_start
    
    # Main vector loop
    # r8 = A_row ptr
    # r11 = x ptr
    # r10 = remaining count
    
.Ldot_vec_loop:
    cmpq    $4, %r10
    jl      .Ldot_vec_end
    vmovupd (%r8), %ymm1
    vmovupd (%r11), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $32, %r8
    addq    $32, %r11
    subq    $4, %r10
    jmp     .Ldot_vec_loop

.Ldot_vec_end:
    # r10 < 4
.Ldot_scalar_start:
    cmpq    $0, %r10
    je      .Ldot_done
    # Scalar tail
    movq    %rax, %rax      # dummy
.Ldot_scalar_loop:
    # Load double from A_row
    movsd   (%r8), %xmm1
    movsd   (%r11), %xmm2
    vmulpd  %xmm1, %xmm2, %xmm2
    vaddpd  %xmm2, %ymm0, %ymm0
    addq    $8, %r8
    addq    $8, %r11
    subq    $1, %r10
    cmpq    $0, %r10
    jne     .Ldot_scalar_loop

.Ldot_done:
    # Horizontal sum of ymm0
    # ymm0 = [s0, s1, s2, s3]
    # Move upper half to ymm1?
    # vextractf128 $1, %ymm0, %xmm1
    vextractf128 $1, %ymm0, %xmm1
    # ymm0 lower is xmm0
    # Add xmm0 and xmm1
    vaddpd  %xmm0, %xmm1, %xmm1
    # Now xmm1 = [s0+s2, s1+s3]
    # Shuffle to add them
    # vshufpd $1, %xmm1, %xmm1, %xmm1  -> [s1+s3, s1+s3, s0+s2, s0+s2]? No.
    # vshufpd $1, %xmm1, %xmm1, %xmm1
    # lane 0 gets lane 1: s1+s3
    # lane 1 gets lane 0: s0+s2
    # So xmm1 = [s1+s3, s0+s2, ...]
    # Wait, vshufpd immediate:
    # 0b01: lane 1.
    # If I want [s1+s3, s0+s2] -> [s0+s2+s1+s3, ...]
    # Let's use haddpd.
    # vhaddpd %xmm1, %xmm1, %xmm1
    # lane 0 = lane 0 + lane 1 of xmm1
    # lane 1 = lane 2 + lane 3 (garbage)
    vhaddpd %xmm1, %xmm1, %xmm1
    # Now xmm1 lane 0 has the sum.
    # Move to scalar? We need to store to tmp[i] (r9)
    movsd   %xmm1, (%r9)
    
    # --- Inner Loop 2: Update y ---
    # y[j] += A[i*n+j] * tmp[i]
    # Load scalar tmp[i] into a vector
    movsd   (%r9), %xmm0
    vbroadcastsd %xmm0, %ymm1   # ymm1 = [tmp[i], tmp[i], tmp[i], tmp[i]]
    
    # Pointers
    leaq    (%r14, %rcx, 8), %r8 # r8 = A_row
    leaq    (%rbx), %r10         # r10 = y
    movq    %r13, %r11           # r11 = n (counter)
    
    # Vector update loop
    cmpq    $4, %r11
    jl      .Lupd_scalar_start
    
.Lupd_vec_loop:
    cmpq    $4, %r11
    jl      .Lupd_vec_end
    vmovupd (%r8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2  # A * scalar
    vmovupd (%r10), %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3  # y + A*scalar
    vmovupd %ymm3, (%r10)
    addq    $32, %r8
    addq    $32, %r10
    subq    $4, %r11
    jmp     .Lupd_vec_loop

.Lupd_vec_end:
.Lupd_scalar_start:
    cmpq    $0, %r11
    je      .Lupd_done
.Lupd_scalar_loop:
    movsd   (%r8), %xmm2
    vmulpd  %xmm0, %xmm2, %xmm2  # A * scalar (scalar in xmm0? No, ymm1 has scalar in all lanes. xmm0 is low part)
    # Wait, I broadcast to ymm1. xmm0 is low 64 bits of ymm1.
    # So xmm0 contains the scalar.
    movsd   (%r10), %xmm3
    vaddpd  %xmm2, %xmm3, %xmm3
    movsd   %xmm3, (%r10)
    addq    $8, %r8
    addq    $8, %r10
    subq    $1, %r11
    cmpq    $0, %r11
    jne     .Lupd_scalar_loop

.Lupd_done:
    # Next iteration
    incq    %rax
    cmpq    %r12, %rax
    jl      .Louter_loop

.Lepilogue:
    addq    $32, %rsp
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    vzeroupper
    ret

    .section .note.GNU-stack,"",@progbits
