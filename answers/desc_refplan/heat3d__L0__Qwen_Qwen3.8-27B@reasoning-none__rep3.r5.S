    .text
    .globl heat3d
    .p2align 4

    .section .rodata
    .align 32
.Lq0125:
    .long 0x3FC00000
    .long 0x3FC00000
    .long 0x3FC00000
    .long 0x3FC00000

    .text

heat3d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11
    pushq   %r8
    pushq   %r9

    # Arguments: rdi=tsteps, rsi=n, rdx=A, rcx=B
    movq    %rdi, %r12      # tsteps
    movq    %rsi, %r13      # n
    movq    %rdx, %r14      # A pointer
    movq    %rcx, %r15      # B pointer

    # Precompute constants
    # rbx = 8*n (byte offset between j lines)
    movq    %r13, %rbx
    salq    $3, %rbx

    # rbp = 8*n*n (byte offset between i planes)
    movq    %r13, %rax
    imulq   %r13, %rax
    salq    $3, %rax
    movq    %rax, %rbp

    # half-steps = 2 * tsteps
    movq    %r12, %r10
    salq    $1, %r10

    # n-1 for loop upper bounds (exclusive)
    movq    %r13, %r11
    leaq    -1(%r11), %r11

    # Vector end for k: 1 + ((n-2) & -4)
    # We want the largest even k such that k+2 < n-1, i.e. k <= n-3, and k+1 <= n-2
    # Actually we process k=1,2,3,4,... in vectors of 4.
    # The vector at k processes k, k+1, k+2, k+3.
    # We need k+3 <= n-2, so k <= n-5.
    # But the plan says: "1 + ((n - 2) & -4)"
    # Let's follow the plan: r11_vec = 1 + ((n-2) & -4)
    # Wait, the plan uses r11 for the end of the vector part over k.
    # Let's compute it in a separate register to avoid confusion.
    # Let's use r11 for the scalar loop bound (n-1) and compute vec_end separately.
    
    # Compute vec_end_k = 1 + ((n-2) & -4)
    # (n-2) & -4 is (n-2) rounded down to multiple of 4.
    # Let's call this VEC_END_K.
    movq    %r13, %rax
    leaq    -2(%rax), %rax   # n - 2
    # Round down to multiple of 4: (n-2) & ~3 = (n-2) - ((n-2) % 4)
    # Or simply: rax = (n-2) & -4
    movq    %rax, %rdx
    andq    $-4, %rdx         # rdx = (n-2) & -4
    leaq    1(%rdx), %rdx     # rdx = 1 + ((n-2) & -4) = VEC_END_K
    movq    %rdx, %r11        # Use r11 for VEC_END_K in the inner loop, we'll reload n-1 for scalar

.Lhalf_step:
    testq   %r10, %r10
    jle     .Ldone

    # Load 0.125 into ymm15
    vmovddup .Lq0125(%rip), %ymm15

    movq    $1, %r8
.Li_loop:
    # i < n-1
    cmpq    %r13, %r8
    leaq    -1(%r13), %rax    # rax = n-1
    cmpq    %rax, %r8
    jge     .Lend_i

    movq    $1, %r9
.Lj_loop:
    # j < n-1
    cmpq    %rax, %r9
    jge     .Lend_j

    # offset = ((i*n + j) * n) * 8
    movq    %r8, %rax
    imulq   %r13, %rax      # i*n
    addq    %r9, %rax       # i*n + j
    imulq   %r13, %rax      # (i*n+j)*n
    salq    $3, %rax        # * 8

    # Source line base: r14 (src) + offset
    movq    %r14, %rcx
    addq    %rax, %rcx      # rcx = src + i,j,0

    # Dest line base: r15 (dst) + offset
    movq    %r15, %rdx
    addq    %rax, %rdx      # rdx = dst + i,j,0

    # Neighbor line bases relative to center line (i,j)
    # i-1: rcx - rbp
    # i+1: rcx + rbp
    # j-1: rcx - rbx
    # j+1: rcx + rbx

    # Vector loop for k
    # We process k from 1 to VEC_END_K in steps of 4
    # But VEC_END_K is stored in r11.
    # Wait, I need to be careful. The vector loop goes while k < VEC_END_K?
    # The plan says: "Vector part: k from 1 while k < r11, step 4"
    # Let's use a register for k_vec. Let's use r10? No, r10 is half-steps.
    # Let's use a new register. We have r8(i), r9(j), r11(vec_end), r12(tsteps), r13(n), r14(src), r15(dst), rbx(8n), rbp(8n2).
    # We can use r10 for k_vec? No, r10 is half-steps counter.
    # Let's use %r11 as the end, and loop k from 1 to r11-1?
    # Actually, if r11 = 1 + ((n-2) & -4), then the vector at k=1 covers 1,2,3,4.
    # We need 1+3 <= n-2 => 4 <= n-2 => n >= 6.
    # If n < 6, (n-2) & -4 might be 0 or small.
    # For n=3: (3-2)&-4 = 1&-4 = 0. r11=1. k<1 is false. No vector.
    # For n=4: (4-2)&-4 = 2&-4 = 0. r11=1. No vector.
    # For n=5: (5-2)&-4 = 3&-4 = 0. r11=1. No vector.
    # For n=6: (6-2)&-4 = 4&-4 = 4. r11=5. k<5. k=1: covers 1,2,3,4. 4<=4 ok. Next k=5: 5<5 false.
    # So the condition "k < r11" works if r11 is the first k NOT to be processed as a vector start?
    # Wait, if k=1 is processed, next is k=5. If r11=5, then k=5 is not processed.
    # So we loop while k < r11.
    
    movq    $1, %r10        # k_vec = 1. Wait, r10 is half-steps!
    # I need to save r10 or use another register.
    # Let's use %r8? No, r8 is i.
    # Let's use %rax? rax is n-1.
    # Let's use a callee saved reg? I have pushed all.
    # Let's use %r11 for end, and loop k in %r10? But r10 is half-steps.
    # I must save r10 or use a different register.
    # Let's swap: use r10 for k_vec and save half-steps elsewhere?
    # Or just decrement r10 after the loops.
    # Let's use %r9? No, r9 is j.
    # Let's use %rax for k_vec.
    
    movq    $1, %rax        # k_vec = 1
    # r11 = VEC_END_K
.Lk_vec_loop:
    cmpq    %r11, %rax
    jge     .Lk_vec_end

    # rax = k_vec
    # center = rcx + 8*k_vec
    # d_i = (rcx + rbp + 8*k) - (2*c) + (rcx - rbp + 8*k)
    # d_j = (rcx + rbx + 8*k) - (2*c) + (rcx - rbx + 8*k)
    # d_k = (rcx + 8*k + 8) - (2*c) + (rcx + 8*k - 8)
    
    # Load center: ymm0
    # rcx is base, rax is k. offset = 8*k.
    # We can compute address: leaq (rcx, rax, 3) ? No, rax is k, not 8k.
    # Better: movq %rax, %rdx; salq $3, %rdx; addq %rdx, %rcx
    # But we need rcx preserved for neighbors.
    # Let's compute addresses in registers.
    
    # base + 8*k
    movq    %rax, %rdx
    salq    $3, %rdx
    leaq    0(%rcx, %rdx), %rdi  # rdi = c_addr (temp)
    
    vmovupd (%rdi), %ymm0        # ymm0 = c

    # c + c
    vaddpd  %ymm0, %ymm0, %ymm1  # ymm1 = 2c

    # i+1 line: rcx + rbp + 8k
    # i-1 line: rcx - rbp + 8k
    # We can compute: (rcx + rbp + 8k) - 2c + (rcx - rbp + 8k)
    # = (rcx + 8k + rbp) + (rcx + 8k - rbp) - 2c
    
    # Let's load i+1 and i-1
    # addr_i_plus = rcx + rbp + 8k
    # addr_i_minus = rcx - rbp + 8k
    
    # To save register pressure, let's compute d_i directly.
    # d_i = A[i+1,j,k] + A[i-1,j,k] - 2*A[i,j,k]
    
    # Load A[i+1,j,k]
    movq    %rax, %rdx
    salq    $3, %rdx
    leaq    0(%rcx, %rdx, 1, %rbp), %r8  # r8 = i+1 addr? No, rbp is 8n2.
    # rcx + 8k + rbp
    leaq    0(%rcx, %rdx, 1, %rbp), %r8
    vmovupd (%r8), %ymm2
    
    # Load A[i-1,j,k]
    leaq    -(%rbp)(%rcx, %rdx, 1), %r9  # Wait, leaq -rbp(rcx, rdx, 1)
    # Actually: leaq 0(%rcx, %rdx, 1) then subq %rbp
    # Or: leaq (%rcx, %rdx, 1, -%rbp)? No, AT&T leaq doesn't allow negative scale?
    # Let's do:
    movq    %rcx, %r9
    addq    %rdx, %r9
    subq    %rbp, %r9
    vmovupd (%r9), %ymm3
    
    # d_i = ymm2 + ymm3 - ymm1 (2c)
    vaddpd  %ymm2, %ymm3, %ymm2
    vsubpd  %ymm1, %ymm2, %ymm2  # ymm2 = d_i

    # d_j = A[i,j+1,k] + A[i,j-1,k] - 2c
    # j+1: rcx + rbx + 8k
    # j-1: rcx - rbx + 8k
    
    # Load j+1
    movq    %rcx, %r8
    addq    %rdx, %r8
    addq    %rbx, %r8
    vmovupd (%r8), %ymm3
    
    # Load j-1
    movq    %rcx, %r9
    addq    %rdx, %r9
    subq    %rbx, %r9
    vmovupd (%r9), %ymm4
    
    # d_j = ymm3 + ymm4 - ymm1
    vaddpd  %ymm3, %ymm4, %ymm3
    vsubpd  %ymm1, %ymm3, %ymm3  # ymm3 = d_j

    # d_k = A[i,j,k+1] + A[i,j,k-1] - 2c
    # k+1: c_addr + 8
    # k-1: c_addr - 8
    
    # c_addr was in rdi
    vmovupd 8(%rdi), %ymm4
    vmovupd -8(%rdi), %ymm5
    
    # d_k = ymm4 + ymm5 - ymm1
    vaddpd  %ymm4, %ymm5, %ymm4
    vsubpd  %ymm1, %ymm4, %ymm4  # ymm4 = d_k

    # result = 0.125 * (d_i + d_j + d_k) + c
    # d_i = ymm2, d_j = ymm3, d_k = ymm4
    
    vaddpd  %ymm2, %ymm3, %ymm2  # d_i + d_j
    vaddpd  %ymm4, %ymm2, %ymm2  # d_i + d_j + d_k
    
    vmulpd  %ymm15, %ymm2, %ymm2  # 0.125 * sum
    
    vaddpd  %ymm0, %ymm2, %ymm2  # + c

    # Store to dst: rdx (dst base) + 8*k
    # Wait, rdx was used for 8k.
    # dst base is in %rdx? No, I used rdx for 8k.
    # Let's retrace.
    # r15 is dst base.
    # I need to add 8k to r15.
    # I have 8k in %rdx.
    
    movq    %r15, %r9
    addq    %rdx, %r9
    vmovupd %ymm2, (%r9)

    addq    $4, %rax
    jmp     .Lk_vec_loop
.Lk_vec_end:

    # Scalar loop for remaining k
    # k starts from rax (which is now >= VEC_END_K, but might have skipped some)
    # Actually, if VEC_END_K was 5, k_vec ended at 5.
    # Scalar should start from max(1, VEC_END_K)?
    # No, vector processed 1,2,3,4. Next is 5.
    # But if VEC_END_K is 1, vector processed nothing. Scalar starts at 1.
    # So scalar starts from rax.
    # Loop while k < n-1.
    
    movq    %rax, %r10  # r10 = k_scalar. Wait, r10 is half-steps!
    # I need to be careful with r10.
    # Let's use %rax for k_scalar in the scalar loop, and restore r10 later?
    # No, r10 is half-steps counter. I can't clobber it.
    # Let's use %r8 for k_scalar? r8 is i.
    # Let's use %r9? r9 is j.
    # Let's use %rax. I will save r10 in another register?
    # Actually, I can just use a local variable on stack? Or use %r11? No, r11 is VEC_END_K.
    # Let's use %r12? No, r12 is tsteps.
    # Let's use %r13? No, r13 is n.
    # Let's use %r14? No, r14 is src.
    # Let's use %r15? No, r15 is dst.
    # Let's use %rbx? No, rbx is 8n.
    # Let's use %rbp? No, rbp is 8n2.
    
    # I have no free registers for k_scalar without saving half-steps.
    # Let's save half-steps in %rax? No, rax is k_vec.
    # Let's swap: use %r10 for k_scalar, and save half-steps in %rax?
    # But rax is k_vec.
    
    # Alternative: The scalar loop can be done with %rax, and I will restore %r10 from %r12?
    # No, r12 is tsteps, not half-steps.
    
    # Let's just use %rax for k_scalar, and I will reload half-steps at the end?
    # No, I need to decrement half-steps.
    
    # Let's save half-steps in %rbx? No, rbx is 8n.
    # Let's save half-steps in %r11? No, r11 is VEC_END_K.
    
    # I think I can just use %rax for the scalar loop counter, and after the loop,
    # I will restore %r10 by... wait, I don't have a copy.
    
    # Let's use %r9 for k_scalar? r9 is j. I can reload j? No, j is the loop var.
    
    # Let's use %r8 for k_scalar? r8 is i.
    
    # OK, let's use the stack. Push r10, use r10 for k_scalar, pop r10.
    # But that's in the inner loop. Expensive.
    
    # Better: Let's use %rax for k_scalar. And I will save half-steps in %r11?
    # No, I need r11 for VEC_END_K? I don't need it after the vector loop.
    # So I can use r11 to save half-steps?
    # But r10 is half-steps. I can move r10 to r11?
    
    movq    %r10, %r11  # Save half-steps in r11. Now r11 is half-steps.
    # But r11 was VEC_END_K. I don't need it anymore.
    
    # Now rax is k_scalar start.
    # Loop while rax < n-1.
    # n-1 is in %rax? No, rax is k_scalar.
    # I need n-1. I have n in r13.
    
    leaq    -1(%r13), %r11  # r11 = n-1? But I just saved half-steps in r11.
    # Conflict.
    
    # Let's use %rbx for n-1? rbx is 8n.
    # Let's compute n-1 in a temp.
    # Let's use %rdx for n-1? rdx is free after vector loop?
    # Yes, rdx was 8k, no longer needed.
    
    leaq    -1(%r13), %rdx  # rdx = n-1
    
    # Now rax is k_scalar.
.Lk_scalar_loop:
    cmpq    %rdx, %rax
    jge     .Lk_scalar_end

    # rax = k
    # Compute addresses again, same as vector but scalar.
    
    movq    %rax, %rdi
    salq    $3, %rdi
    leaq    0(%rcx, %rdi), %r8  # r8 = c_addr
    
    movsd   (%r8), %xmm0        # c
    
    # i+1
    movq    %rcx, %r9
    addq    %rdi, %r9
    addq    %rbp, %r9
    movsd   (%r9), %xmm1
    
    # i-1
    movq    %rcx, %r9
    addq    %rdi, %r9
    subq    %rbp, %r9
    movsd   (%r9), %xmm2
    
    # d_i = xmm1 + xmm2 - 2*xmm0
    addsd   %xmm1, %xmm2
    movsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1
    subsd   %xmm1, %xmm2  # xmm2 = d_i

    # j+1
    movq    %rcx, %r9
    addq    %rdi, %r9
    addq    %rbx, %r9
    movsd   (%r9), %xmm1
    
    # j-1
    movq    %rcx, %r9
    addq    %rdi, %r9
    subq    %rbx, %r9
    movsd   (%r9), %xmm3
    
    # d_j = xmm1 + xmm3 - 2*xmm0
    addsd   %xmm1, %xmm3
    movsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1
    subsd   %xmm1, %xmm3  # xmm3 = d_j

    # k+1
    movsd   8(%r8), %xmm1
    # k-1
    movsd   -8(%r8), %xmm4
    
    # d_k = xmm1 + xmm4 - 2*xmm0
    addsd   %xmm1, %xmm4
    movsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1
    subsd   %xmm1, %xmm4  # xmm4 = d_k

    # result = 0.125 * (d_i + d_j + d_k) + c
    # d_i = xmm2, d_j = xmm3, d_k = xmm4
    addsd   %xmm2, %xmm3
    addsd   %xmm4, %xmm3
    mulsd   .Lq0125(%rip), %xmm3
    addsd   %xmm0, %xmm3

    # Store to dst: r15 + rdi
    movq    %r15, %r9
    addq    %rdi, %r9
    movsd   %xmm3, (%r9)

    incq    %rax
    jmp     .Lk_scalar_loop
.Lk_scalar_end:

    # Restore half-steps from r11
    movq    %r11, %r10

    incq    %r9       # j++
    jmp     .Lj_loop
.Lend_j:
    incq    %r8       # i++
    jmp     .Li_loop
.Lend_i:
    # Swap source and destination
    xchgq   %r14, %r15
    decq    %r10
    jmp     .Lhalf_step
.Ldone:
    vzeroupper
    popq    %r9
    popq    %r8
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
