    .text
    .globl gemm
    .type gemm, @function

gemm:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %r10
    pushq %r11
    pushq %r8
    pushq %rcx
    subq $16, %rsp

    # Save alpha and beta in callee-saved XMM registers
    movsd %rcx, -8(%rbp)
    movsd %r8, -16(%rbp)
    # r9 = C, [rsp+...] = A, B (need to load them)
    # Stack layout after subq $16, %rsp:
    # [rsp+0] = A (originally [rsp+8] before push)
    # [rsp+8] = B (originally [rsp+16] before push)
    # Wait, let's just use the original stack arguments directly before modifying stack too much.
    # Actually, the arguments are at fixed offsets from RSP at entry.
    # Entry RSP:
    # [rsp+0] = return address
    # [rsp+8] = A (7th arg)
    # [rsp+16] = B (8th arg)
    
    # Let's reload them into r10 and r11
    # But we already pushed some registers. Let's just grab them now.
    # Current RSP has changed.
    # It's easier to save alpha/beta to callee-saved xmm regs first.
    vmovsd (%rcx), %xmm15  # This is wrong, rcx is alpha (a double value in a GPR? No, in SysV x86_64, floating point args are in xmm0-xmm7)
    
    # CORRECTION: System V x86_64 calling convention:
    # Integer args: rdi, rsi, rdx, rcx, r8, r9
    # FP args: xmm0, xmm1, xmm2, xmm3, xmm4, xmm5, xmm6, xmm7
    # So:
    # rdi = ni
    # rsi = nj
    # rdx = nk
    # rcx = (unused for FP, but wait)
    # Actually, the arguments are:
    # 1. ni (rdi)
    # 2. nj (rsi)
    # 3. nk (rdx)
    # 4. alpha (xmm0)
    # 5. beta (xmm1)
    # 6. C (rcx)
    # 7. A (r8)
    # 8. B (r9)
    # 9. ... 
    # Wait, let me re-check.
    # C is a pointer (integer type). A is pointer. B is pointer.
    # alpha, beta are doubles.
    # Order:
    # 1. ni (long) -> rdi
    # 2. nj (long) -> rsi
    # 3. nk (long) -> rdx
    # 4. alpha (double) -> xmm0
    # 5. beta (double) -> xmm1
    # 6. C (double*) -> rcx
    # 7. A (const double*) -> r8
    # 8. B (const double*) -> r9
    
    # So my initial plan was slightly off on which GPRs hold pointers.
    # Let's fix the register setup.
    
    # We already pushed rbp, rbx, r12, r13, r14, r15, r10, r11, r8, rcx.
    # Wait, I pushed r8 and rcx which contain A and C! I overwrote them on stack but I still have them in regs?
    # No, `pushq %r8` puts r8 on stack. R8 still holds A.
    # `pushq %rcx` puts rcx on stack. RCX still holds C.
    # So I can still use them.
    
    # Let's assign:
    movq %rdi, %r12   # r12 = ni
    movq %rsi, %r13   # r13 = nj
    movq %rdx, %r14   # r14 = nk
    
    # Save alpha and beta to callee-saved xmm
    vmovsd %xmm0, %xmm15  # alpha
    vmovsd %xmm1, %xmm14  # beta
    
    movq %r8, %r10    # r10 = A base
    movq %r9, %r11    # r11 = B base
    movq %rcx, %r15   # r15 = C base (using r15 to keep rcx free or just use r15)
    # Actually, let's keep C in r15.
    
    # Loop variables:
    # rbx = i (row index)
    # r8 = j (col block index)
    # rdi = k (dot product index)
    
    xorl %ebx, %ebx   # i = 0
    .Lloop_i:
    cmpq %r12, %rbx
    jge .Lend_i
    
    # Calculate base pointers for row i
    # A_row = A + i * nk
    # C_row = C + i * nj
    # B is accessed by k and j, so we handle inside.
    
    movq %r14, %rcx
    imulq %rbx, %rcx       # rcx = i * nk
    movq %r10, %r8
    leaq (,%rcx,8), %r8    # r8 = A + i*nk*8 (pointer to start of row i in A)
    
    movq %r13, %rcx
    imulq %rbx, %rcx       # rcx = i * nj
    movq %r15, %rcx
    leaq (,%r13,8), %rcx   # Wait, I need to add to C base.
    # Let's do it cleaner:
    movq %r15, %rdi        # Use rdi as temp for C row base? No, rdi is k loop.
    # Let's use r15 as C base, and compute C row pointer in rsi? No, rsi is nj.
    # Let's use a dedicated register or just compute offset.
    
    # C_row_ptr = C + i * nj * 8
    movq %r15, %r12        # Temp C base? No r12 is ni.
    # Let's use %r11? No, r11 is B base.
    # Let's use %rax? Caller saved, fine.
    movq %r15, %rax
    movq %r13, %rdx
    imulq %rbx, %rdx
    leaq (,%rdx,8), %rax   # rax = C + i*nj*8
    
    # Middle loop: j blocks
    xorl %e8, %e8          # j = 0
    .Lloop_j_block:
    cmpq %r13, %r8
    jge .Lend_j_block
    
    # Check if we can do a full vector block (4 columns)
    movq %r13, %rcx
    subq %r8, %rcx         # rcx = nj - j
    cmpq $4, %rcx
    jl .Ltail_j
    
    # Vector block: process 4 columns starting at j
    # Zero accumulator ymm0
    vzeroall %ymm0         # ymm0 = 0 (4 doubles)
    
    # Inner loop: k
    xorl %edi, %edi        # k = 0
    .Lloop_k_vec:
    cmpq %r14, %rdi
    jge .Lend_k_vec
    
    # Load a = A[i][k]
    # A ptr = r8 + k*8
    movsd (%r8,%rdi,8), %xmm2   # xmm2 = A[i][k]
    
    # Load b_vec = B[k][j:j+4]
    # B ptr = B + k*nj + j
    # We have B base in r11.
    # B_row_base = B + k*nj
    # Then add j*8
    
    # Calculate B offset
    movq %r13, %rcx
    imulq %rdi, %rcx       # rcx = k * nj
    leaq (,%r8,8), %rcx    # rcx = k*nj*8 + j*8  (since r8 holds j in this context)
    # Wait, r8 is j. But r8 is also used as A row pointer above!
    # CONFLICT: I used r8 for A row pointer.
    
    # Let's re-assign registers to avoid conflict.
    # A_row_ptr -> %r10 (A base + i*nk*8)
    # B_base -> %r11
    # C_row_ptr -> %rax
    # j -> %r8
    # k -> %rdi
    # ni -> %r12
    # nj -> %r13
    # nk -> %r14
    
    # Let's redo the pointer setup for row i.
    
    # A_row_ptr = A + i*nk*8
    movq %r10, %r9          # Temp A row ptr in r9? r9 was B base.
    # Let's use %rbx? No, rbx is i.
    # Let's use %rsi? No, rsi is nj.
    # Let's use %r10 for A base, and compute A row in %r11? No.
    
    # Let's stick to these mappings:
    # r12: ni
    # r13: nj
    # r14: nk
    # r10: A base
    # r11: B base
    # r15: C base
    # rbx: i
    # r8: j (current col block start)
    # rdi: k (current row in B / col in A)
    # r9: A_row_ptr (A + i*nk)
    # rax: C_row_ptr (C + i*nj)
    
    # Recalculate A_row_ptr and C_row_ptr
    movq %r10, %r9
    movq %r14, %rcx
    imulq %rbx, %rcx
    leaq (,%rcx,8), %r9      # r9 = A + i*nk*8
    
    movq %r15, %rax
    movq %r13, %rcx
    imulq %rbx, %rcx
    leaq (,%rcx,8), %rax     # rax = C + i*nj*8
    
    # Now j loop
    xorl %e8, %e8
    .Lloop_j_block:
    cmpq %r13, %r8
    jge .Lend_j_block
    
    movq %r13, %rcx
    subq %r8, %rcx
    cmpq $4, %rcx
    jl .Ltail_j
    
    # Process 4 columns: j, j+1, j+2, j+3
    vzeroall %ymm0
    
    xorl %edi, %edi
    .Lloop_k_vec:
    cmpq %r14, %rdi
    jge .Lend_k_vec
    
    # a = A[i][k] -> A_row_ptr + k*8
    movsd (%r9,%rdi,8), %xmm2
    
    # Broadcast a to ymm
    vbroadcastsd (%r9,%rdi,8), %ymm2  # ymm2 = a
    
    # B offset: B + k*nj + j
    # k = rdi, nj = r13, j = r8
    movq %r13, %rcx
    imulq %rdi, %rcx
    leaq (%r8,8), %rcx
    leaq (%r11,%rcx,1), %rcx  # rcx = B + (k*nj + j/8? No)
    # Wait, leaq (%r8,8) gives address with r8*8? No.
    # r8 is j (index). We need byte offset.
    # offset = (k * nj + j) * 8
    # Let's compute k*nj first.
    movq %r13, %rcx
    imulq %rdi, %rcx     # rcx = k * nj
    addq %r8, %rcx        # rcx = k * nj + j
    leaq (%r11,%rcx,8), %r10  # r10 temp for B ptr? r10 is A base!
    
    # Use a different register for B ptr. Let's use %rsi? No, rsi=nj.
    # Let's use %rdx? rdx=nk.
    # Let's use %rcx? We just used it.
    # Let's use %r11? r11 is B base. We can overwrite if we don't need it later in this iteration?
    # We need B base for the next k iteration? No, we recalculate each time.
    # So we can use %r11 as temp pointer.
    
    leaq (%r11,%rcx,8), %r11  # r11 = B + (k*nj + j) * 8
    
    # Load 4 doubles from B
    vmovupd %ymm1, (%r11)
    
    # Multiply
    vmulpd %ymm2, %ymm1
    # ymm1 = a * b_vec
    
    # Accumulate
    vaddpd %ymm1, %ymm0
    
    incq %rdi
    jmp .Lloop_k_vec
    
    .Lend_k_vec:
    # ymm0 has sum_k (a_k * b_k_vec)
    # Finalize: C[i][j:j+4] = alpha * ymm0 + beta * C[i][j:j+4]
    
    # C ptr = C_row_ptr + j*8
    leaq (%rax,%r8,8), %rax  # rax = C + i*nj*8 + j*8
    
    # Load C
    vmovupd %ymm1, (%rax)
    
    # Multiply C by beta
    vmulpd %xmm14, %ymm1
    
    # Multiply acc by alpha
    vmulpd %xmm15, %ymm0
    
    # Add
    vaddpd %ymm1, %ymm0
    
    # Store
    vmovupd %ymm0, (%rax)
    
    addq $4, %r8
    jmp .Lloop_j_block
    
    .Lend_j_block:
    addq $1, %rbx
    jmp .Lloop_i
    
    .Lend_i:
    leave
    ret

# NOTE: I skipped the tail handling in the above quick draft. I need to add it.
# Also, I used vzeroall which is AVX512? No, vzeroall is AVX512.
# For AVX2, we use vzeroall? No, vzeroall is AVX512.
# Use vxorpd %ymm0, %ymm0, %ymm0 or vmovapd with zero?
# Actually, `vzeroall` zeroes all 16 YMM registers. It is AVX512.
# For AVX2, we should use `vxorpd %ymm0, %ymm0, %ymm0`.

# Let's write the full correct version.
