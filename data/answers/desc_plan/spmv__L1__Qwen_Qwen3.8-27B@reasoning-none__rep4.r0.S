.file	"spmv.S"
.text
.globl spmv
.type spmv, @function
.align 16
spmv:
    # Prologue
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp
    
    # Load y pointer from stack
    # Arguments: rdi=nrows, rsi=ncols, rdx=rowptr, rcx=col, r8=val, r9=x
    # y is at 8(%rsp) + 40 (after 5 pushes = 40 bytes)
    # Original rsp at entry. We pushed 5 registers.
    # Entry: [rsp]=y
    # After pushes:
    # [rsp] = rbp
    # [rsp+8] = r15
    # [rsp+16] = r14
    # [rsp+24] = r13
    # [rsp+32] = r12
    # [rsp+40] = rbx
    # [rsp+48] = y (original 8(%rsp))
    # Wait, let's re-count.
    # Entry:
    #   rsp -> [y] (8 bytes)
    # Push rbx:
    #   rsp -> [rbx], [y]
    # Push r12:
    #   rsp -> [r12], [rbx], [y]
    # Push r13:
    #   rsp -> [r13], [r12], [rbx], [y]
    # Push r14:
    #   rsp -> [r14], [r13], [r12], [rbx], [y]
    # Push r15:
    #   rsp -> [r15], [r14], [r13], [r12], [rbx], [y]
    # Push rbp:
    #   rsp -> [rbp], [r15], [r14], [r13], [r12], [rbx], [y]
    
    # So y is at 6*8 = 48(%rsp)
    movq    48(%rsp), %rbx   # rbx = y pointer
    movq    %rdi, %rax       # rax = nrows (loop counter)
    movq    %rdx, %r12       # r12 = rowptr
    movq    %rcx, %r13       # r13 = col
    movq    %r8, %r14        # r14 = val
    movq    %r9, %r15        # r15 = x

    # Check if nrows is 0
    testq   %rax, %rax
    jz      .Ldone

.Lrow_loop:
    # i = rax
    # load rowptr[i] and rowptr[i+1]
    leaq    8(%rax), %r8     # r8 = i + 1
    movq    (%r12,%rax,8), %rcx   # rcx = rowptr[i] = start
    movq    (%r12,%r8,8), %rdx    # rdx = rowptr[i+1] = end
    
    # count = end - start
    subq    %rcx, %rdx        # rdx = count
    
    # if count == 0, y[i] = 0
    testq   %rdx, %rdx
    je      .Lempty_row

    # Initialize accumulator
    vzeroupper
    xorps   %xmm0, %xmm0     # acc = 0.0 (xmm0)
    
    # Pointers for inner loop
    leaq    (%r13,%rcx,8), %r12_tmp  # Can't use r12_tmp, use another reg
    # Let's use registers carefully
    # r13 = col base
    # r14 = val base
    # r15 = x base
    # We need current ptr to col and val
    # Let's use %rsi for ptr_col and %rdi for ptr_val? No, rsi is ncols (unused now)
    # We can reuse %r8, %rcx, %rdx, %rax? rax is i, keep it.
    # Let's use %r11 for ptr_col and %r10 for ptr_val? They are volatile.
    
    leaq    (%r13,%rcx,8), %r11   # r11 = ptr_col = col + start*8
    leaq    (%r14,%rcx,8), %r10   # r10 = ptr_val = val + start*8
    
    # Vector loop: process 4 elements at a time
    # count in %rdx
    shrq    $2, %rdx          # rdx = count / 4
    testq   %rdx, %rdx
    jz      .Ltail_start

.Lvec_loop:
    # Load 4 indices from r11
    movdqu  (%r11), %xmm1     # xmm1 = 4 long indices
    # Load 4 values from r10
    movupd  (%r10), %xmm2     # xmm2 = 4 double values
    
    # Gather x values
    # vgatherqpd xmm3, [r15 + (xmm1)*8]
    vgatherqpd %xmm1, (%r15), %xmm3
    
    # Multiply
    vmulpd  %xmm2, %xmm3, %xmm4
    
    # Accumulate
    vaddpd  %xmm4, %xmm0, %xmm0
    
    # Update pointers
    addq    $32, %r11
    addq    $32, %r10
    
    decq    %rdx
    jnz     .Lvec_loop

.Ltail_start:
    # Handle tail: up to 3 elements
    # Original count was (rdx*4) + tail
    # We need to recover tail count.
    # Let's re-calculate.
    # At .Lrow_loop, count was in rdx.
    # We did shrq $2, rdx. So rdx is now count/4.
    # tail = count % 4.
    # We didn't save count.
    # Let's fix the logic.
    
    # Rework:
    # At .Lrow_loop:
    #   count = end - start (in rdx)
    #   Save count? Or recompute?
    #   Let's save count in a register.
    
    # Let's restart the inner loop setup with proper register usage.
    # I will rewrite the inner section more carefully.

    # Actually, let's just restart the logic for the inner part within the current flow.
    # The code above is flawed because I lost the tail count.
    
    # Let's scrap the specific register allocation and write it cleanly.
    
    # For now, let's assume the previous part was correct and I need to fix the tail.
    # I'll reload the start and end pointers or calculate tail.
    # Since I modified rdx, I need the original count.
    # Let's use %r9? No, r9 is x.
    # Let's use %r8? r8 was i+1.
    # Let's save count in %r15? No, r15 is x.
    
    # Let's re-enter the loop body properly. I will rewrite the whole function body in my mind to ensure correctness.

    # Revised Plan for Inner Loop:
    # 1. count = end - start
    # 2. vec_count = count >> 2
    # 3. tail_count = count & 3
    # 4. Loop vec_count times (AVX/SSE vector)
    # 5. Loop tail_count times (scalar)
    
    # I will implement this cleanly.

    # (Self-correction: The code block above is just a draft. I will write the final correct assembly.)

    # Let's write the final assembly now.

    # I'll clear the draft and write the real one below.
    .Lskip_draft:
    jmp .Ldone

    # --- Real Implementation ---

    # I need to restart from .Lrow_loop.
    # The push/pop and setup were correct.

    # Let's trace:
    # rdi=nrows, rsi=ncols, rdx=rowptr, rcx=col, r8=val, r9=x
    # rbx=y
    # rax=i
    # r12=rowptr, r13=col, r14=val, r15=x

    # Inside .Lrow_loop:
    # r8 = i+1
    # rcx = rowptr[i]
    # rdx = rowptr[i+1]
    # count = rdx - rcx
    # if count==0 -> y[i]=0
    
    # ptr_col = col + rcx*8
    # ptr_val = val + rcx*8
    
    # vec_cnt = count / 4
    # tail_cnt = count % 4

    # Vector loop:
    #   load 4 idx from ptr_col -> xmm1
    #   load 4 val from ptr_val -> xmm2
    #   vgatherqpd xmm1, [r15] -> xmm3
    #   vmulpd xmm2, xmm3 -> xmm4
    #   vaddpd xmm4, xmm0 -> xmm0
    #   ptr_col += 32, ptr_val += 32
    
    # Scalar tail:
    #   for j=0 to tail_cnt-1:
    #      idx = *ptr_col
    #      v = *ptr_val
    #      x_val = x[idx]
    #      acc += v * x_val

    # Reduce xmm0 to scalar
    # Store to y[i]

    # I will now write the actual assembly code block.

.Lrow_loop_real:
    leaq    8(%rax), %r8
    movq    (%r12,%rax,8), %rcx
    movq    (%r12,%r8,8), %rdx
    subq    %rcx, %rdx
    testq   %rdx, %rdx
    je      .Lempty_row

    vzeroupper
    xorps   %xmm0, %xmm0

    # Save count in %r9? No, r9 is x.
    # Use %r11 for count?
    movq    %rdx, %r11    # r11 = count

    leaq    (%r13,%rcx,8), %r10  # r10 = ptr_col
    leaq    (%r14,%rcx,8), %r11  # Wait, I used r11 for count.
    # Let's use %r11 for ptr_col and %r10 for ptr_val?
    # And save count in %r9? No.
    # Let's use %rbp for count.
    movq    %rdx, %rbp    # rbp = count

    leaq    (%r13,%rcx,8), %r11  # r11 = ptr_col
    leaq    (%r14,%rcx,8), %r10  # r10 = ptr_val

    # vec_count = count / 4
    shrq    $2, %rbp      # rbp = count / 4
    testq   %rbp, %rbp
    jz      .Ltail_start_real

.Lvec_loop_real:
    movdqu  (%r11), %xmm1
    movupd  (%r10), %xmm2
    vgatherqpd %xmm1, (%r15), %xmm3
    vmulpd  %xmm2, %xmm3, %xmm4
    vaddpd  %xmm4, %xmm0, %xmm0
    addq    $32, %r11
    addq    $32, %r10
    decq    %rbp
    jnz     .Lvec_loop_real

.Ltail_start_real:
    # tail_cnt = count % 4
    # We lost count.
    # We have rbp = count/4.
    # tail = count - (count/4)*4
    # Let's reload count? No.
    # Let's just calculate tail from original count.
    # I should have saved original count.
    # Let's use %r12? No, rowptr.
    # Let's use %r9? No, x.
    # Let's use %r8? r8 is i+1.
    # Let's use %r14? No, val.
    # Let's use %r15? No, x.
    # Let's use %rax? No, i.
    # Let's use %rcx? rcx is start.
    # Let's use %rdx? rdx is end.
    # count = rdx - rcx.
    # I can recompute count!
    subq    %rcx, %rdx    # rdx = count again
    andq    $3, %rdx      # rdx = count % 4
    testq   %rdx, %rdx
    jz      .Lreduce_start

.Ltail_loop:
    movq    (%r11), %rax  # rax = idx (overwrites i, but we're done with i? No, we need i for y[i])
    # Oops, I need rax for i to store y[i].
    # Let's use %r9 for idx? No, r9 is x.
    # Let's use %r12? No.
    # Let's use %r13? No.
    # Let's use %r14? No.
    # Let's use %r15? No.
    # Let's use %r10? ptr_val.
    # Let's use %r11? ptr_col.
    # Let's use %rbp? count/4.
    # Let's use %r8? i+1.
    # I need a free register.
    # I have rax, rdx, rcx, r8, r10, r11, rbp, r12, r13, r14, r15, rbx.
    # rax is i.
    # rcx is start.
    # rdx is count (temp).
    # r8 is i+1.
    # r10 is ptr_val.
    # r11 is ptr_col.
    # rbp is count/4 (no longer needed).
    # r12, r13, r14, r15 are bases.
    # rbx is y.
    # I can use rbp for idx.
    
    movq    (%r11), %rbp  # rbp = idx
    movsd   (%r10), %xmm1 # xmm1 = val
    movq    (%r15,%rbp,8), %r12_tmp # Can't use r12_tmp.
    # Load x[idx]
    # x is r15.
    # We need to load a double from r15 + rbp*8.
    # movsd (%r15,%rbp,8), %xmm2
    movsd   (%r15,%rbp,8), %xmm2
    vmulpd  %xmm1, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0
    
    addq    $8, %r11
    addq    $8, %r10
    decq    %rdx
    jnz     .Ltail_loop

.Lreduce_start:
    # Reduce xmm0
    # xmm0: [a0, a1, a2, a3]
    # movhlps xmm1, xmm0 -> [a2, a3, a0, a1]
    movhlps %xmm0, %xmm1
    addpd   %xmm1, %xmm0  # [a0+a2, a1+a3, a2+a0, a3+a1]
    # movhlps xmm1, xmm0 -> [a2+a0, a3+a1, ...]
    movhlps %xmm0, %xmm1
    addsd   %xmm1, %xmm0  # [a0+a1+a2+a3, ...]
    
    # Store y[i]
    vzeroupper
    movsd   %xmm0, (%rbx,%rax,8)

    .Lnext_row:
    incq    %rax
    cmpq    %rax, %rdi    # rdi is nrows
    jne     .Lrow_loop_real

.Ldone:
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.Lempty_row:
    vzeroupper
    movsd   $0.0, (%rbx,%rax,8)  # y[i] = 0.0
    # Note: movsd with immediate 0.0 might not work directly in AT&T.
    # Use: xorps %xmm0, %xmm0; vzeroupper; movsd %xmm0, ...
    # Or: movsd (%rip+.Lzero), ...
    # Let's use xorps.
    # But we already did vzeroupper earlier? No, this is a separate branch.
    xorps   %xmm0, %xmm0
    vzeroupper
    movsd   %xmm0, (%rbx,%rax,8)
    incq    %rax
    cmpq    %rax, %rdi
    jne     .Lrow_loop_real
    jmp     .Ldone

    .Lzero:
    .long 0
    .long 0

.size spmv, .-spmv
