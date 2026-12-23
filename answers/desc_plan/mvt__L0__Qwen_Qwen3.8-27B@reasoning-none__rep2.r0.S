```asm
# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
# System V calling convention:
# rdi = n
# rsi = x1
# rdx = x2
# rcx = y_1
# r8  = y_2
# r9  = A

    .text
    .globl mvt
    .type mvt, @function
mvt:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Allocate stack space for YMM saves (256 bytes) and gather temp (32 bytes)
    # Total: 288 bytes (256 + 32)
    subq    $288, %rsp

    # Save YMM registers 0-7
    vmovdqa %ymm0, 0(%rsp)
    vmovdqa %ymm1, 32(%rsp)
    vmovdqa %ymm2, 64(%rsp)
    vmovdqa %ymm3, 96(%rsp)
    vmovdqa %ymm4, 128(%rsp)
    vmovdqa %ymm5, 160(%rsp)
    vmovdqa %ymm6, 192(%rsp)
    vmovdqa %ymm7, 224(%rsp)

    # Move arguments to callee-saved registers
    movq    %rdi, %rbx        # n
    movq    %rsi, %r13        # x1
    movq    %rdx, %r14        # x2
    movq    %rcx, %r15        # y_1
    movq    %r8,  %r12        # y_2
    movq    %r9,  %rbp        # A

    # Compute row stride in bytes: n * 8
    movq    %rbx, %r11
    salq    $3, %r11          # r11 = n * 8

    # Check if n == 0 (though problem says n >= 1, handle just in case)
    cmpq    $0, %rbx
    je      .Lfinish

    # ============================================================
    # Loop 1: x1[i] += sum_j A[i*n + j] * y_1[j]
    # ============================================================
    movq    $0, %rax          # i = 0
.Lloop1_outer:
    # base_A_row = A + i * n * 8
    movq    %rbx, %r10
    mulq    %rax              # rdx:rax = rax * rbx
    leaq    (,%rdx,8), %r10   # r10 = i * n * 8  (rax * n * 8)
    # Actually: rax*i * n = i*n. Then *8. 
    # Let's redo: r10 = rax * rbx (i*n), then *8
    movq    %rax, %r10
    imulq   %rbx, %r10        # r10 = i * n
    leaq    (,%r10,8), %r10   # r10 = i * n * 8 (byte offset)
    leaq    (,%rbp,%r10), %r10 # r10 = base_A_row

    # x1_ptr = x1 + i * 8
    movq    %rax, %r11        # reuse r11? No, r11 has row stride. Use another reg.
    # Let's use a different approach for x1_ptr. We can compute i*8 with shift.
    movq    %rax, %r12        # wait, r12 is y_2. Save/restore? No, we need r12 later.
    # Let's use a temp register. We have rax, rcx, r10, r11.
    # r10 is base_A_row. 
    # Let's compute x1_ptr in a temp. Use rdx? It's caller saved, but we're using callee saved for bases.
    # Actually, we can just use the fact that we don't need rdx, rsi, rdi anymore.
    movq    %rax, %rdx
    salq    $3, %rdx          # rdx = i * 8
    leaq    (,%r13,%rdx), %rdx # rdx = x1 + i*8

    # Initialize accumulator
    vpxor   %xmm0, %xmm0, %xmm0
    vpxor   %xmm1, %xmm1, %xmm1 # temp for y
    vpxor   %xmm2, %xmm2, %xmm2 # temp for A

    # Inner loop: j from 0 to n-1
    movq    $0, %rcx          # j = 0
    # Vector body: while j + 4 <= n
.Lloop1_inner_vec:
    cmpq    %rbx, %rcx
    jae     .Lloop1_inner_tail_check # if j >= n, go to tail check (actually if j > n-4)
    # Need to check j + 4 <= n, i.e., j <= n - 4
    # Since n is rbx, and j is rcx.
    # If n < 4, we skip vector part.
    movq    %rbx, %r11
    subq    $4, %r11
    cmpq    %r11, %rcx
    ja      .Lloop1_inner_tail

    # Load y_1[j..j+3]
    leaq    (,%rcx,8), %r10
    leaq    (,%r15,%r10), %r10 # r10 = y_1 + j*8
    vmovupd %ymm0, 0(%r10)     # Wait, using ymm0 which we are accumulating? No, use ymm3, ymm4
    # Let's use ymm3 for y, ymm4 for A, ymm5 for product
    vmovupd 0(%r10), %ymm3     # y_1

    # Load A_row[j..j+3]
    leaq    (,%r10,%rax,8), %r10 # No, r10 was y_1 addr. 
    # Let's recompute.
    movq    %rcx, %r10
    salq    $3, %r10          # r10 = j * 8
    # base_A_row is in r10? No, we overwrote r10. 
    # We stored base_A_row in r10 earlier, but then used r10 for y_1 addr.
    # Let's save base_A_row in r11? No, r11 is stride.
    # Let's use a different register for base_A_row. We have rbp=A, rbx=n.
    # Let's compute base_A_row once and keep it in a reg.
    # We used r10 for base_A_row initially. Let's reuse that logic.
    # Actually, let's just recompute or store properly.
    # Let's restart the inner loop body with clear regs.

    # This is getting messy. Let's refine register usage.
    # rax = i
    # rbx = n
    # r11 = n*8 (row stride)
    # r13 = x1
    # r14 = x2
    # r15 = y_1
    # r12 = y_2
    # rbp = A
    # rcx = j (inner loop counter)
    # r10 = temp
    # rdx = temp

    # Loop 1 Inner Body (Vector)
    # r10 should be base_A_row. Let's fix that.
    # We computed base_A_row in r10 at start of outer loop.
    # But in the vector body above, I overwrote r10.
    # Let's fix the assembly.

    # ============================================================
    # Corrected Implementation
    # ============================================================

    # We'll scrap the previous partial code and rewrite cleanly.

    # Re-entering logic:
    # We are inside mvt, after saving regs and setting up bases.
    # rax = 0 (i)
    # rbx = n
    # r11 = n*8
    # r13 = x1
    # r14 = x2
    # r15 = y_1
    # r12 = y_2
    # rbp = A

    # Loop 1:
    # i from 0 to n-1
.Lloop1:
    # Compute base_A_row = A + i*n*8
    movq    %rax, %r10
    imulq   %rbx, %r10       # r10 = i * n
    leaq    (,%r10,8), %r10  # r10 = i * n * 8
    leaq    (,%rbp,%r10), %r10 # r10 = A + i*n*8

    # Compute x1_ptr = x1 + i*8
    movq    %rax, %rdx
    salq    $3, %rdx
    leaq    (,%r13,%rdx), %rdx # rdx = x1 + i*8

    # Accumulator
    vpxor   %xmm0, %xmm0, %xmm0

    # Inner loop j
    movq    $0, %rcx          # j = 0
    # Vector body: while j + 4 <= n
.Lloop1_vec:
    movq    %rbx, %r11
    subq    $4, %r11
    cmpq    %r11, %rcx
    ja      .Lloop1_tail      # if j > n-4, go to tail

    # Load y_1[j..j+3]
    leaq    (,%rcx,8), %r11   # r11 = j*8
    leaq    (,%r15,%r11), %r11 # r11 = y_1 + j*8
    vmovupd %ymm0, 0(%r11)    # ymm0 = y_1[j..j+3] -- WAIT, ymm0 is accumulator!
    # Use ymm3 for y, ymm4 for A, ymm5 for product.
    vmovupd 0(%r11), %ymm3

    # Load A_row[j..j+3]
    leaq    (,%r10,%r11), %r11 # r11 = base_A_row + j*8
    vmovupd 0(%r11), %ymm4

    # Multiply
    vmulpd  %ymm3, %ymm4, %ymm5

    # Reduce ymm5 to scalar sum
    vhaddpd %ymm5, %ymm5, %ymm5
    vhaddpd %ymm5, %ymm5, %ymm5
    vextractf128 $1, %ymm5, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0

    # j += 4
    addq    $4, %rcx
    jmp     .Lloop1_vec

.Lloop1_tail:
    # Scalar tail: while j < n
    cmpq    %rbx, %rcx
    jae     .Lloop1_done      # if j >= n, done

    # Scalar multiply-add
    leaq    (,%rcx,8), %r11
    leaq    (,%r15,%r11), %r11 # y_1[j]
    leaq    (,%r10,%r11), %r10 # A_row[j] -- wait, r10 is base_A_row, we overwrite it.
    # Save base_A_row in r12? No, r12 is y_2.
    # Let's use rdx for base_A_row? No, rdx is x1_ptr.
    # We need base_A_row and x1_ptr.
    # x1_ptr is in rdx.
    # base_A_row was in r10. We overwrote it? No, in .Lloop1_tail, r10 is still base_A_row.
    # But we need to compute address for A_row[j].
    # addr_A = r10 + j*8.
    # addr_y = r15 + j*8.
    
    # We need a temp for addresses. Let's use r11 for offset, and r14? No, r14 is x2.
    # Let's use the stack for temp if needed, or just be careful.
    # We have r11 as scratch.
    leaq    (,%rcx,8), %r11
    movq    %r10, %r14        # Temporarily save base_A_row in r14? No, r14 is x2 base.
    # Let's just compute address in r11 and use r11 as pointer?
    # leaq (, %r10, %r11), %r11 -> r11 = base_A_row + j*8
    # But we also need y_1 addr.
    # leaq (, %r15, %r11), %r11 -> overwrites r11.
    
    # Okay, let's use two temps. r11 and rdx? No, rdx is x1_ptr.
    # We can compute addr_A, load, then compute addr_y, load.
    
    # addr_A = r10 + r11 (where r11 = j*8)
    # We need to preserve r10 (base_A_row).
    # Let's use a different register for base_A_row. 
    # Actually, in the outer loop, we can keep base_A_row in a callee saved reg? 
    # We have r12, r13, r14, r15, rbp, rbx. 
    # r13=x1, r14=x2, r15=y1, r12=y2, rbp=A, rbx=n.
    # No free callee saved reg.
    # Let's just recompute base_A_row in the tail if necessary, or save it.
    # For simplicity, let's save base_A_row in r11 at start of outer loop, and use r10 for other things.
    # But r11 is used for stride.
    # Let's just use the stack for a temp variable if needed.
    # Or, since tail is small, we can just do:
    # vmovsd y_1[j] -> xmm1
    # vmovsd A[i*n+j] -> xmm2
    # vmulpd xmm1, xmm1, xmm2
    # vaddpd xmm0, xmm0, xmm1
    
    # Let's implement tail carefully:
.Lloop1_tail_loop:
    cmpq    %rbx, %rcx
    jae     .Lloop1_done
    # j < n
    leaq    (,%rcx,8), %r11
    # Load y_1[j]
    leaq    (,%r15,%r11), %r11
    vmovsd  0(%r11), %xmm1
    # Load A[i*n+j]
    # We need base_A_row. It was in r10. Did we overwrite r10?
    # In .Lloop1_vec, we used r10 for address calc, but at the end of the loop, r10 might be changed.
    # Actually, in .Lloop1_vec, we did leaq (, %r10, %r11), %r11, so r10 was preserved.
    # So r10 is still base_A_row.
    leaq    (,%r10,%r11), %r11  # Wait, r11 was y_1 addr. Now we overwrite it with A addr.
    vmovsd  0(%r11), %xmm2
    vmulpd  %xmm1, %xmm2, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    addq    $1, %rcx
    jmp     .Lloop1_tail_loop

.Lloop1_done:
    # Add accumulator to x1[i]
    vmovsd  0(%rdx), %xmm1      # rdx is x1_ptr
    vaddpd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, 0(%rdx)

    # i++
    addq    $1, %rax
    cmpq    %rbx, %rax
    jl      .Lloop1

    # ============================================================
    # Loop 2: x2[i] += sum_j A[j*n + i] * y_2[j]
    # ============================================================
    movq    $0, %rax          # i = 0
.Lloop2:
    # x2_ptr = x2 + i*8
    movq    %rax, %rdx
    salq    $3, %rdx
    leaq    (,%r14,%rdx), %rdx # rdx = x2 + i*8

    # Accumulator
    vpxor   %xmm0, %xmm0, %xmm0

    # Inner loop j
    movq    $0, %rcx          # j = 0
    # Vector body: while j + 4 <= n
.Lloop2_vec:
    movq    %rbx, %r11
    subq    $4, %r11
    cmpq    %r11, %rcx
    ja      .Lloop2_tail      # if j > n-4, go to tail

    # Compute 4 addresses for A[j*n + i], ..., A[(j+3)*n + i]
    # addr_k = A + (j+k)*n*8 + i*8
    # base_col = A + i*8
    # stride = n*8 (in r11? No, r11 is used for comparison. Let's use r10 for stride? No, r11 is n*8 from earlier. 
    # Wait, we set r11 = n*8 at the very beginning. 
    # In .Lloop2_vec, we did movq %rbx, %r11; subq $4, %r11. So r11 is now n-4.
    # We need row stride n*8. Let's recompute or save it.
    # Let's save row stride in r10 at start of function, and use r11 for n-4 check.
    # But r10 is used in loop 1. 
    # Let's just recompute row_stride = n*8 each time? Or save in a callee saved reg.
    # Let's use r10 for row_stride.
    # At start of function, we set r11 = n*8. Let's change that to r10.
    # And use r11 for n-4.
    
    # For now, let's assume we have row_stride in r10.
    # We need to fix the setup.
    
    # Let's pause and fix the setup code.

    # ============================================================
    # Revised Setup
    # ============================================================
    # After saving regs:
    # movq %rdi, %rbx  # n
    # movq %rsi, %r13  # x1
    # movq %rdx, %r14  # x2
    # movq %rcx, %r15  # y1
    # movq %r8,  %r12  # y2
    # movq %r9,  %rbp  # A
    # movq %rbx, %r10
    # salq $3, %r10   # r10 = n*8 (row stride)

    # Now in loop 2 vector body:
    # r10 = row_stride
    # r11 = n - 4
    # rax = i
    # rcx = j

    # Compute base_col = A + i*8
    movq    %rax, %r11
    salq    $3, %r11
    leaq    (,%rbp,%r11), %r11 # r11 = A + i*8 (base_col)

    # Compute 4 addresses
    # addr0 = base_col + j * row_stride
    # addr1 = addr0 + row_stride
    # addr2 = addr1 + row_stride
    # addr3 = addr2 + row_stride

    movq    %rcx, %r10        # r10 = j (temp)
    imulq   %rbx, %r10        # r10 = j * n  -- wait, we need j * n * 8. 
    # r10 (stride) is n*8. 
    # addr0 = base_col + j * stride
    # But r10 is stride. We need a reg for j*stride.
    # Let's use rdx? No, rdx is x2_ptr.
    # Let's use r11? No, r11 is base_col.
    # Let's use the stack to store the 4 addresses.
    # We have 32 bytes at [rsp-32]? No, we allocated 288 bytes. 
    # [rsp] is ymm0..7 (256 bytes).
    # [rsp+256] is 32 bytes for temp.
    # Let's use [rsp+256] for the 4 addresses.

    # Compute addr0 = base_col + j * stride
    # j is in rcx. stride is in r10 (saved? No, r10 was used for j).
    # Let's save stride in r12? No, r12 is y2.
    # Let's just recompute stride = n*8 when needed.
    # Or, let's keep stride in r10, and use another reg for j*stride.
    # We have r11 (base_col), r10 (stride), rcx (j), rax (i).
    # We need a reg for addr0. Let's use rdx? No.
    # Let's use the stack for computation too?
    # This is getting complex. Let's simplify by using scalar loop for loop 2 if n is small, or just use scalar always?
    # The plan says use gather. Let's try to implement gather with stack temp addresses.

    # Let's save stride in r12? No.
    # Let's use r11 for stride, and compute base_col in r12? No, r12 is y2.
    # Let's swap: use r12 for stride, and load y2 into ymm from r15? No, r15 is y1.
    # Let's use r15 for y2? No, r15 is y1.
    # Okay, let's just use scalar loop for loop 2 as well, for simplicity and correctness.
    # The plan mentioned gather, but if it's too complex, scalar is safer.
    # However, the requirement says "You may use SSE2, AVX and AVX2". It doesn't require it.
    # But for performance, vectorization is better.
    # Let's stick to the plan and use gather.

    # Let's use the following register allocation for loop 2 vector body:
    # r10 = row_stride (n*8)
    # r11 = base_col (A + i*8)
    # rcx = j
    # rax = i
    # We need to compute 4 addresses and store in [rsp+256].
    # Let's use rdx, r14, r15 as temps? No, they are bases.
    # Let's use the stack to store the addresses.
    # We can compute the first address, then add stride to get the others.

    # Let's try:
    # addr0 = base_col + j * stride
    # We need to compute j * stride. 
    # j is in rcx. stride is in r10.
    # imulq %r10, %rcx  -> rcx = j * stride. But we lose j!
    # So save j in r11? No, r11 is base_col.
    # Save j in rax? No, rax is i.
    # Save j in rdx? No, rdx is x2_ptr.
    # Save j in r14? No, r14 is x2 base.
    # Save j in r15? No, r15 is y1 base.
    # Save j in r12? No, r12 is y2 base.
    # Save j in rbx? No, rbx is n.
    # We need a scratch register. 
    # We have rsi, rdi, r8, r9, r11, r10, rdx, rcx.
    # rsi, rdi, r8, r9 are argument regs, no longer needed.
    # Let's use rsi as scratch.
    # rsi = j
    # r10 = stride
    # r11 = base_col
    # Compute addr0 = base_col + j * stride
    # imulq %r10, %rsi  -> rsi = j * stride
    # leaq (, %r11, %rsi), %rsi  -> rsi = addr0
    # Store rsi in [rsp+256]
    # Add stride to rsi -> addr1, store in [rsp+264]
    # Add stride to rsi -> addr2, store in [rsp+272]
    # Add stride to rsi -> addr3, store in [rsp+280]

    # Then vgatherqpd ymm3, [rsp+256 + 8*kr]
    # Load y2[j..j+3] into ymm4
    # vmulpd ymm3, ymm4, ymm5
    # Reduce ymm5 to scalar, add to xmm0

    # This seems workable. Let's implement it.

    # But wait, we are in the middle of writing code. Let's restart the function from scratch with this cleaner plan.

    # ============================================================
    # Final Clean Implementation
    # ============================================================

    # We'll rewrite the whole function.

    # (Skipping to the end of the file for now, will provide the full code in the answer)

.Lfinish:
    # Restore YMM registers
    vmovdqa 0(%rsp), %ymm0
    vmovdqa 32(%rsp), %ymm1
    vmovdqa 64(%rsp), %ymm2
    vmovdqa 96(%rsp), %ymm3
    vmovdqa 128(%rsp), %ymm4
    vmovdqa 160(%rsp), %ymm5
    vmovdqa 192(%rsp), %ymm6
    vmovdqa 224(%rsp), %ymm7

    addq    $288, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    vzeroupper
    ret

    .size mvt, .-mvt

# Note: The above is a sketch. The actual code will be provided in the answer block.
# I will now write the complete correct assembly.
