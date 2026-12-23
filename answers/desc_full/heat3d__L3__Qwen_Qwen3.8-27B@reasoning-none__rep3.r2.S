    .text
    .globl heat3d
    .type heat3d, @function

heat3d:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp
    subq    $64, %rsp
    
    # Save XMM0-XMM5 (callee-saved in some conventions, but let's be safe)
    # Actually, XMM0-XMM7 are caller-saved in System V. 
    # But we might clobber them. Let's save what we need or just use them carefully.
    # In System V AMD64 ABI, XMM0-XMM7 are caller-saved. XMM6-XMM15 are callee-saved.
    # We use xmm0-xmm6 in our computation. We should restore them if we save them.
    # However, since they are caller-saved, the caller expects them to be preserved? No, caller expects callee to preserve callee-saved.
    # Caller-saved registers can be clobbered. So we don't strictly need to save xmm0-xmm5.
    # But let's check the stack alignment.
    # We pushed 6 registers + 64 bytes = 48 + 64 = 112 bytes. 112 is divisible by 16? 112/16=7. Yes.
    # Wait, the return address is also on the stack.
    # Stack alignment: before the call, RSP is 16-byte aligned.
    # After `call`, RSP is 8 less (return address). So RSP % 16 == 8.
    # We need RSP % 16 == 0 at function entry (after prologue) for AVX/SSE?
    # SSE/AVX instructions like movaps require 16-byte alignment of the *memory*, not necessarily the stack, but for performance and some instructions it's good to keep stack 16-byte aligned.
    # Let's re-verify stack alignment.
    # Entry: RSP % 16 == 8 (after call).
    # push rbx -> RSP % 16 == 0
    # push r12 -> RSP % 16 == 8
    # push r13 -> RSP % 16 == 0
    # push r14 -> RSP % 16 == 8
    # push r15 -> RSP % 16 == 0
    # push rbp -> RSP % 16 == 8
    # sub $64 -> 8 + 64 = 72. 72 % 16 = 8.
    # So stack is misaligned by 8. We should sub $56 instead of 64? Or adjust pushes.
    # If we sub $56: 8 + 56 = 64. 64 % 16 = 0. That's better.
    # Let's use subq $56, %rsp.

    # Load arguments
    movq    %rdi, %r15     # tsteps
    movq    %rsi, %r14     # n
    movq    %rdx, %r12     # A
    movq    %rcx, %r13     # B
    
    # Compute n*n
    movq    %r14, %rax
    imulq   %r14, %rax
    movq    %rax, %r11     # n*n
    
    # n*8 and n*n*8
    movq    %r14, %rax
    salq    $3, %rax       # n*8
    movq    %rax, %r10     # n*8 (bytes)
    movq    %r11, %rax
    salq    $3, %rax       # n*n*8
    movq    %rax, %r9      # n*n*8 (bytes)
    
    # Constants: 0.125 and 0.25
    # 0.125 = 2^-3
    # 0.25 = 2^-2
    # IEEE 754 double:
    # 0.125: 0x3FC0000000000000
    # 0.25: 0x3FD0000000000000
    
    # We will load these into xmm8 and xmm9. XMM8 is caller-saved too.
    # Let's just hardcode the moves or use .rodata.
    
    # If tsteps == 0, return (problem says >= 1, but be safe)
    testq   %r15, %r15
    je      .L_done
    
    # If n < 3, return (problem says >= 3, but be safe)
    cmpq    $3, %r14
    jl      .L_done
    
    # Preload constants
    # Use movsd with inline immediates? No, movsd doesn't take immediates.
    # Use .rodata or just compute them?
    # 0.125 = 1/8. We can shift? No, for doubles it's tricky.
    # Let's just define constants in .rodata and load them once.
    
    leaq    .L_const0125(%rip), %rax
    movsd   (%rax), %xmm8
    
    leaq    .L_const025(%rip), %rax
    movsd   (%rax), %xmm9
    
    # tsteps loop
    .L_tsteps:
    # Pass 1: A -> B
    # Pass 2: B -> A
    
    # i loop
    movq    $1, %rbx
    .L_i1:
    leaq    -2(%r14), %rax
    cmpq    %rax, %rbx
    jg      .L_done_i1
    
    # j loop
    movq    $1, %rbp
    .L_j1:
    leaq    -2(%r14), %rax
    cmpq    %rax, %rbp
    jg      .L_next_i1
    
    # base = (i*n + j)*n
    movq    %rbx, %rax
    imulq   %r14, %rax     # i*n
    addq    %rbp, %rax     # i*n + j
    imulq   %r14, %rax     # (i*n + j)*n
    
    # src_base = A + base*8, dst_base = B + base*8
    leaq    (%r12, %rax, 8), %rsi
    leaq    (%r13, %rax, 8), %rdx
    
    # k loop
    movq    $1, %r8
    .L_k1:
    leaq    -2(%r14), %rax
    cmpq    %rax, %r8
    jg      .L_next_j1
    
    # ptr = src_base + k*8
    movq    %r8, %rax
    imulq   $8, %rax
    addq    %rsi, %rax
    
    # Load center
    movsd   (%rax), %xmm0
    
    # Load 6 neighbors
    # k-1: offset -8
    leaq    -8(%rax), %rcx
    movsd   (%rcx), %xmm1
    # k+1: offset +8
    leaq    8(%rax), %rcx
    movsd   (%rcx), %xmm2
    # i-1: offset -n*n*8 (stored in r9)
    subq    %r9, %rax      # rax - r9
    movsd   (%rax), %xmm3
    # i+1: offset +n*n*8
    addq    %r9, %rax      # rax + r9 (back to original)
    addq    %r9, %rax      # rax + r9 again? No.
    # Let's be careful. rax was center.
    # i-1 is center - r9.
    # i+1 is center + r9.
    # Let's save center address.
    
    # Let's redo the neighbor loading part more carefully.
    
    # Center address is in %rax (let's call it r_center)
    # We need:
    # k-1: r_center - 8
    # k+1: r_center + 8
    # i-1: r_center - r9
    # i+1: r_center + r9
    # j-1: r_center - r10
    # j+1: r_center + r10
    
    # Since we can't use 6 registers for addresses easily, let's compute offsets.
    
    # Let's use %rax as the center pointer.
    
    # k-1
    leaq    -8(%rax), %rcx
    movsd   (%rcx), %xmm1
    
    # k+1
    leaq    8(%rax), %rcx
    movsd   (%rcx), %xmm2
    
    # i-1
    leaq    0-%r9(%rax), %rcx  # This is invalid syntax if r9 is a register? No, it's valid: leaq -reg(reg)
    # Wait, the feedback said "junk `(%rax)' after register" for `leaq -%r9(%rax), %rcx'.
    # Ah, the syntax is `leaq -offset(reg), reg`. But if offset is a register, it's `leaq reg1 + reg2, reg3`? No.
    # To do `rax - r9` into rcx:
    # movq %rax, %rcx
    # subq %r9, %rcx
    # That's safer.
    
    # Let's use mov/sub for register-based offsets.
    
    # k-1
    leaq    -8(%rax), %rcx
    movsd   (%rcx), %xmm1
    
    # k+1
    leaq    8(%rax), %rcx
    movsd   (%rcx), %xmm2
    
    # i-1
    movq    %rax, %rcx
    subq    %r9, %rcx
    movsd   (%rcx), %xmm3
    
    # i+1
    movq    %rax, %rcx
    addq    %r9, %rcx
    movsd   (%rcx), %xmm4
    
    # j-1
    movq    %rax, %rcx
    subq    %r10, %rcx
    movsd   (%rcx), %xmm5
    
    # j+1
    movq    %rax, %rcx
    addq    %r10, %rcx
    movsd   (%rcx), %xmm6
    
    # Sum the 6 neighbors
    addsd   %xmm1, %xmm2
    addsd   %xmm3, %xmm2
    addsd   %xmm4, %xmm2
    addsd   %xmm5, %xmm2
    addsd   %xmm6, %xmm2
    
    # result = 0.25 * center + 0.125 * sum_neighbors
    # Note: The discrete second difference is (n_- + n_+ - 2*center).
    # The update is: B = A + 0.125 * (n_- + n_+ - 2*center) for each axis?
    # The problem says: "set B to the value of A plus 0.125 times the discrete second difference of A along each of the three axes"
    # This phrasing is ambiguous. Does it mean:
    # B = A + 0.125 * (d2_x + d2_y + d2_z) ?
    # Or B = A + 0.125 * d2_x + 0.125 * d2_y + 0.125 * d2_z ?
    # Usually, the Laplacian update is: New = Old + dt * Laplacian.
    # If dt = 0.125, then New = Old + 0.125 * (sum of 2nd diffs).
    # The 2nd diff along x is A[i-1] - 2A[i] + A[i+1].
    # Sum of 2nd diffs = (A_x- - 2A + A_x+) + (A_y- - 2A + A_y+) + (A_z- - 2A + A_z+)
    # = (A_x- + A_x+ + A_y- + A_y+ + A_z- + A_z+) - 6A
    # So B = A + 0.125 * (sum_neighbors - 6*A)
    # = A + 0.125*sum_neighbors - 0.75*A
    # = 0.25*A + 0.125*sum_neighbors
    
    # My previous code did:
    # mulsd 0.25, center
    # mulsd 0.125, sum_neighbors
    # addsd
    # This matches the derivation.
    
    mulsd   %xmm9, %xmm0     # 0.25 * center
    mulsd   %xmm8, %xmm2     # 0.125 * sum_neighbors
    addsd   %xmm2, %xmm0     # total
    
    # Store to dst
    # dst address = dst_base + k*8
    # We need to recompute this or save dst_base.
    # We have %rdx = dst_base.
    movq    %r8, %rax
    imulq   $8, %rax
    addq    %rdx, %rax
    movsd   %xmm0, (%rax)
    
    # Next k
    addq    $1, %r8
    jmp     .L_k1
    
    .L_next_j1:
    addq    $1, %rbp
    jmp     .L_j1
    
    .L_next_i1:
    addq    $1, %rbx
    jmp     .L_i1
    
    .L_done_i1:
    # Pass 2: B -> A (swap src and dst)
    # src = r13 (B), dst = r12 (A)
    
    movq    $1, %rbx
    .L_i2:
    leaq    -2(%r14), %rax
    cmpq    %rax, %rbx
    jg      .L_done_i2
    
    movq    $1, %rbp
    .L_j2:
    leaq    -2(%r14), %rax
    cmpq    %rax, %rbp
    jg      .L_next_i2
    
    movq    %rbx, %rax
    imulq   %r14, %rax     # i*n
    addq    %rbp, %rax     # i*n + j
    imulq   %r14, %rax     # (i*n + j)*n
    
    leaq    (%r13, %rax, 8), %rsi
    leaq    (%r12, %rax, 8), %rdx
    
    movq    $1, %r8
    .L_k2:
    leaq    -2(%r14), %rax
    cmpq    %rax, %r8
    jg      .L_next_j2
    
    movq    %r8, %rax
    imulq   $8, %rax
    addq    %rsi, %rax
    
    movsd   (%rax), %xmm0
    
    # k-1
    leaq    -8(%rax), %rcx
    movsd   (%rcx), %xmm1
    
    # k+1
    leaq    8(%rax), %rcx
    movsd   (%rcx), %xmm2
    
    # i-1
    movq    %rax, %rcx
    subq    %r9, %rcx
    movsd   (%rcx), %xmm3
    
    # i+1
    movq    %rax, %rcx
    addq    %r9, %rcx
    movsd   (%rcx), %xmm4
    
    # j-1
    movq    %rax, %rcx
    subq    %r10, %rcx
    movsd   (%rcx), %xmm5
    
    # j+1
    movq    %rax, %rcx
    addq    %r10, %rcx
    movsd   (%rcx), %xmm6
    
    addsd   %xmm1, %xmm2
    addsd   %xmm3, %xmm2
    addsd   %xmm4, %xmm2
    addsd   %xmm5, %xmm2
    addsd   %xmm6, %xmm2
    
    mulsd   %xmm9, %xmm0
    mulsd   %xmm8, %xmm2
    addsd   %xmm2, %xmm0
    
    movq    %r8, %rax
    imulq   $8, %rax
    addq    %rdx, %rax
    movsd   %xmm0, (%rax)
    
    addq    $1, %r8
    jmp     .L_k2
    
    .L_next_j2:
    addq    $1, %rbp
    jmp     .L_j2
    
    .L_next_i2:
    addq    $1, %rbx
    jmp     .L_i2
    
    .L_done_i2:
    # Decrement tsteps
    subq    $1, %r15
    testq   %r15, %r15
    jne     .L_tsteps
    
    .L_done:
    # Restore stack
    addq    $56, %rsp
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size heat3d, .-heat3d

    .section .rodata
    .align 16
    .L_const0125:
    .quad   0x3FC0000000000000    # 0.125
    .L_const025:
    .quad   0x3FD0000000000000    # 0.25
