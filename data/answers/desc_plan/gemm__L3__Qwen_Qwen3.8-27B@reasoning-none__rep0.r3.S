    .section .text
    .globl gemm
    .type gemm, @function
    .align 16

gemm:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load arguments into convenient registers
    # %rdi = ni, %rsi = nj, %rdx = nk
    # %rcx = alpha (pointer), %r8 = beta (pointer), %r9 = C
    # A and B are on stack
    # Since we pushed 6 registers, stack offsets are:
    # [rsp+8]  = return address
    # [rsp+16] = A (7th arg)
    # [rsp+24] = B (8th arg)
    
    movq    16(%rsp), %r12      # r12 = A pointer
    movq    24(%rsp), %r13      # r13 = B pointer
    movq    %rdi, %r15          # r15 = ni
    movq    %rdx, %rbx          # rbx = nk
    movq    %r9,  %r14          # r14 = C pointer
    # %rsi = nj

    # Precompute B row stride in bytes (nj * 8)
    movq    %rsi, %rax
    imulq   $8, %rax
    movq    %rax, %r11          # r11 = nj * 8

    # Load alpha and beta into YMM registers
    # alpha is in %rcx, beta is in %r8 (these are pointers? No, in System V AMD64 ABI, 
    # scalar doubles are passed in xmm registers if available. 
    # Wait, let's re-check the ABI. 
    # Integer/pointer args: RDI, RSI, RDX, RCX, R8, R9, then stack.
    # Floating point args: XMM0, XMM1, XMM2, XMM3, XMM4, XMM5.
    # The prototype is: void gemm(long ni, long nj, long nk, double alpha, double beta, double *C, const double *A, const double *B)
    # 
    # Let's map the arguments:
    # 1. long ni       -> %rdi
    # 2. long nj       -> %rsi
    # 3. long nk       -> %rdx
    # 4. double alpha  -> %xmm0
    # 5. double beta   -> %xmm1
    # 6. double *C     -> %rcx
    # 7. const double *A -> %r8
    # 8. const double *B -> %r9
    # 
    # My previous mapping was wrong. Let's fix the register assignments.
    
    # Redo register assignment based on correct ABI:
    # %rdi = ni
    # %rsi = nj
    # %rdx = nk
    # %xmm0 = alpha
    # %xmm1 = beta
    # %rcx = C
    # %r8  = A
    # %r9  = B
    
    # Let's restart the prologue logic with correct regs.
    # First, let's not use the previous movs, we'll overwrite them or just start fresh in the code below.
    
    # For this correction, I will rewrite the whole function body correctly.

    # Correct Argument Mapping:
    # %rdi: ni
    # %rsi: nj
    # %rdx: nk
    # %xmm0: alpha
    # %xmm1: beta
    # %rcx: C
    # %r8: A
    # %r9: B

    # Save necessary values in callee-saved registers
    movq    %r8,  %r12          # r12 = A pointer
    movq    %r9,  %r13          # r13 = B pointer
    movq    %rcx, %r14          # r14 = C pointer
    movq    %rdi, %r15          # r15 = ni
    movq    %rdx, %rbx          # rbx = nk
    # %rsi = nj (caller saved, but we won't clobber it if careful, or save it)
    # Actually, let's save nj too just in case, or use it carefully.
    # We need nj for stride and bounds.
    movq    %rsi, %r11          # r11 = nj (also used for stride calculation later, but let's keep value first)
    
    # Calculate stride for B (nj * 8)
    # Let's use r10 for nj*8? No, r10 is caller saved.
    # Let's calculate stride = nj * 8.
    # We can use a temporary register.
    
    # Let's re-evaluate scratch registers.
    # We need:
    # r12: A
    # r13: B
    # r14: C
    # r15: ni
    # rbx: nk
    # r11: nj
    # 
    # We need one more for stride (nj * 8). Let's call it stride_b.
    # We can compute it once.
    # stride_b = r11 * 8.
    # We can store it in a caller-saved reg if we don't clobber it in inner loops, 
    # but we will clobber rcx, rdx, rax, r8, r9, r10.
    # So we need a callee-saved reg for stride_b? 
    # We have r12, r13, r14, r15, rbx used.
    # rbp is also callee-saved and available.
    # Let's use rbp for stride_b.
    
    movq    %r11, %rax
    imulq   $8, %rax
    movq    %rax, %rbp          # rbp = nj * 8 (stride for B)

    # Load alpha and beta into YMM
    # %xmm0 contains alpha, %xmm1 contains beta
    vbroadcastsd %xmm0, %ymm2   # ymm2 = alpha
    vbroadcastsd %xmm1, %ymm3   # ymm3 = beta
    vzeroupper

    # i = 0
    xorl    %r10d, %r10d        # r10 = i

loop_i:
    cmpq    %r15, %r10
    jge     end_i

    # Compute row pointers for this i
    # A_row_ptr = A + i * nk * 8
    movq    %r10, %rax
    imulq   %rbx, %rax
    shlq    $3, %rax
    addq    %r12, %rax
    movq    %rax, %r9           # r9 = A_row_ptr

    # C_row_ptr = C + i * (nj * 8)
    movq    %r10, %rax
    imulq   %rbp, %rax
    addq    %r14, %rax
    movq    %rax, %r8           # r8 = C_row_ptr

    # j_vec = 0
    xorl    %edi, %edi          # rdi (lower 32 bits) = j_vec, zero extends to rdi

vec_j_loop:
    # Check if we can process 4 more columns
    # rdi holds current j index
    leaq    4(%rdi), %rax
    cmpq    %r11, %rax          # compare j+4 with nj
    jg      end_vec_j

    # Set up pointers for vectorized k-loop
    movq    %r9, %rcx           # rcx = A_ptr
    movq    %rdi, %rax
    shlq    $3, %rax
    addq    %r13, %rax          # rax = B_ptr (start of this column block)
    movq    %rdi, %rdx
    shlq    $3, %rdx
    addq    %r8, %rdx           # rdx = C_ptr (for this column block)

    # k = 0
    xorl    %ebp, %ebp          # ebp = k

    # Initialize accumulator
    vpxor   %ymm0, %ymm0, %ymm0  # ymm0 = 0 (accumulator)

    # k-loop for vectorized columns
    testq   %rbx, %rbx
    je      end_k_vec

k_loop_vec:
    vmovsd  (%rcx), %xmm1       # load A[i][k]
    vbroadcastsd %xmm1, %ymm1   # broadcast to ymm1
    vmovupd (%rax), %ymm4       # load 4 B values: B[k][j..j+3]
    vmulpd  %ymm1, %ymm4, %ymm4 # ymm4 = A * B
    vaddpd  %ymm0, %ymm4, %ymm0 # ymm0 += ymm4

    addq    $8, %rcx            # A_ptr += 8
    addq    %rbp, %rax          # B_ptr += nj * 8
    incq    %rbp                # Wait, rbp is stride! I used rbp for k in previous draft? No, I used rbp for stride.
    # I need a register for k.
    # I used ebp for k in the previous draft. But ebp is part of rbp.
    # So I cannot use rbp for stride AND ebp for k.
    # Let's fix this.
    
    # I need to swap register usage.
    # Let's use r10 for stride? No, r10 is used for i loop.
    # Let's use rax for stride? No, rax is used for address calc.
    
    # Let's restart register allocation for the inner loop.
    # Callee saved:
    # r12: A
    # r13: B
    # r14: C
    # r15: ni
    # rbx: nk
    # r11: nj
    # rbp: stride_b (nj*8)
    
    # Scratch (caller saved, can be used):
    # rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11 (already used), r12...
    # Wait, r11 is callee saved? No, r11 is caller saved.
    # Callee saved: rbx, rbp, r12-r15, rsp.
    # So r11 is caller saved. I should not rely on it across function boundaries, but within function it's fine if I don't call others.
    # But I used r11 for nj. That's okay.
    
    # The problem is I need a register for k.
    # I can use r10 for k? No, r10 is i.
    # I can use r8 for k? No, r8 is C_row_ptr.
    # I can use r9 for k? No, r9 is A_row_ptr.
    # I can use rax for k? No, rax is used for address.
    
    # Let's use a different strategy for the i-loop register.
    # Instead of r10 for i, let's use r12 for A, r13 for B, r14 for C, r15 for ni, rbx for nk, r11 for nj, rbp for stride.
    # That leaves r12-r15, rbx, rbp.
    # I need one for i.
    # I can use r10 for i.
    # I need one for k.
    # I can use r11 for k? No, r11 is nj.
    # I can use r8 for k? No, r8 is C_row.
    # I can use r9 for k? No, r9 is A_row.
    # I can use rax for k? No, rax is address.
    # I can use rcx for k? No, rcx is A_ptr.
    # I can use rdx for k? No, rdx is C_ptr.
    
    # It seems I am running low on 64-bit registers.
    # Let's reduce the number of pointers held in registers.
    
    # Alternative:
    # Compute addresses on the fly?
    # Or save/restore some?
    
    # Let's try this allocation:
    # r12: A
    # r13: B
    # r14: C
    # r15: ni
    # rbx: nk
    # r11: nj
    # rbp: stride_b
    # r10: i
    # 
    # In the j-loop:
    # rdi: j
    # 
    # In the k-loop:
    # We need pointers for A, B, C.
    # We can compute them each iteration? No, that's slow.
    # We need 3 pointers: A_ptr, B_ptr, C_ptr.
    # And k counter.
    # And accumulator (ymm0).
    
    # Available registers:
    # rax, rcx, rdx, rsi, r8, r9, r10 (used for i), r11 (used for nj), r12-r15 (used), rbx (used), rbp (used).
    # rsi is available!
    # r8, r9 are available if I move A_row and C_row to other regs?
    
    # Let's move A_row to r8 and C_row to r9.
    # Then in j-loop, I need 3 pointers for k-loop.
    # I can use rax for A_ptr, rdx for B_ptr, rcx for C_ptr.
    # And rsi for k.
    
    # Let's trace:
    # r8 = A_row
    # r9 = C_row
    # 
    # j-loop:
    # rdi = j
    # 
    # k-loop setup:
    # rax = r8 (A_ptr)
    # rdx = B_base + j*8
    # rcx = r9 + j*8
    # rsi = 0 (k)
    # 
    # k-loop body:
    # ...
    # rax += 8
    # rdx += stride
    # rsi++
    
    # This works! rsi is free.
    
    # Let's implement this.

    # First, fix the previous code's register conflict.
    
    # Reset prologue to ensure correct setup.
    # (I will rewrite the whole file to be clean)

    # --- START OF REWRITTEN CODE ---

    # Prologue
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments
    # %rdi: ni, %rsi: nj, %rdx: nk
    # %xmm0: alpha, %xmm1: beta
    # %rcx: C, %r8: A, %r9: B

    movq    %r8,  %r12      # A
    movq    %r9,  %r13      # B
    movq    %rcx, %r14      # C
    movq    %rdi, %r15      # ni
    movq    %rdx, %rbx      # nk
    movq    %rsi, %r11      # nj

    # Stride for B = nj * 8
    imulq   $8, %r11        # r11 = nj * 8 (stride_b)
    movq    %r11, %rbp      # rbp = stride_b

    # Vectors for alpha/beta
    vbroadcastsd %xmm0, %ymm2
    vbroadcastsd %xmm1, %ymm3
    vzeroupper

    # Outer loop i
    xorl    %r10d, %r10d    # i = 0

loop_i:
    cmpq    %r15, %r10
    jge     end_i

    # Pointers for row i
    # A_row = A + i * nk * 8
    leaq    (%r12, %r10, 8), %rax  # This is wrong, need i*nk*8
    # A[i][0] = A + i * nk * 8
    movq    %r10, %rax
    imulq   %rbx, %rax
    shlq    $3, %rax
    addq    %r12, %rax
    movq    %rax, %r8       # r8 = A_row

    # C_row = C + i * nj * 8
    movq    %r10, %rax
    imulq   %rbp, %rax      # rbp = nj*8
    addq    %r14, %rax
    movq    %rax, %r9       # r9 = C_row

    # Inner loop j (vectorized)
    xorl    %edi, %edi      # j = 0

vec_j_loop:
    # Check if j + 4 <= nj
    leaq    4(%rdi), %rax
    cmpq    %r11, %rax
    jg      end_vec_j

    # Setup k-loop pointers
    movq    %r8, %rax       # A_ptr
    # B_ptr = B + j * 8
    movq    %rdi, %rdx
    shlq    $3, %rdx
    addq    %r13, %rdx
    # C_ptr = C_row + j * 8
    movq    %rdi, %rcx
    shlq    $3, %rcx
    addq    %r9, %rcx

    # k = 0
    xorl    %esi, %esi      # rsi (lower 32) = k

    # Accumulator
    vpxor   %ymm0, %ymm0, %ymm0

    testq   %rbx, %rbx
    je      end_k_vec

k_loop_vec:
    vmovsd  (%rax), %xmm1
    vbroadcastsd %xmm1, %ymm1
    vmovupd (%rdx), %ymm4
    vmulpd  %ymm1, %ymm4, %ymm4
    vaddpd  %ymm0, %ymm4, %ymm0

    addq    $8, %rax
    addq    %rbp, %rdx
    incq    %rsi
    cmpq    %rbx, %rsi
    jl      k_loop_vec

end_k_vec:
    # C = beta * C + alpha * acc
    vmovupd (%rcx), %ymm1
    vmulpd  %ymm3, %ymm1, %ymm1
    vmulpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx)
    vzeroupper

    addq    $4, %rdi
    jmp     vec_j_loop

end_vec_j:
    # Scalar remainder
    cmpq    %rdi, %r11
    jge     end_i_increment

scalar_j_loop:
    cmpq    %rdi, %r11
    jge     end_i_increment

    # Setup pointers for scalar column j
    movq    %r8, %rax       # A_ptr
    movq    %rdi, %rdx
    shlq    $3, %rdx
    addq    %r13, %rdx      # B_ptr
    movq    %rdi, %rcx
    shlq    $3, %rcx
    addq    %r9, %rcx       # C_ptr

    xorl    %esi, %esi      # k = 0

    # Scalar accumulator
    vpxor   %xmm0, %xmm0, %xmm0

    testq   %rbx, %rbx
    je      end_k_scalar

k_loop_scalar:
    vmovsd  (%rax), %xmm1
    vmovsd  (%rdx), %xmm2
    vmulpd  %xmm1, %xmm2, %xmm2
    vaddpd  %xmm0, %xmm2, %xmm0

    addq    $8, %rax
    addq    %rbp, %rdx
    incq    %rsi
    cmpq    %rbx, %rsi
    jl      k_loop_scalar

end_k_scalar:
    # C = beta * C + alpha * acc
    vmovsd  (%rcx), %xmm1
    vmulpd  %xmm3, %xmm1, %xmm1
    vmulpd  %ymm2, %xmm0, %xmm0   # ymm2 has alpha, xmm0 has acc
    vaddpd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx)
    vzeroupper

    addq    $1, %rdi
    jmp     scalar_j_loop

end_i_increment:
    incq    %r10
    jmp     loop_i

end_i:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
