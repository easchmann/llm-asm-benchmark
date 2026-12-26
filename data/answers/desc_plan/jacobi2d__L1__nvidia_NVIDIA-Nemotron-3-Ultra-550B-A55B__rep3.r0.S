.section .rodata
.align 16
const_0_2:
    .long 0x33333333      // 0.2 in IEEE 754 single precision (lower 32 bits of double)
    .long 0x3FC99999      // upper 32 bits
    // Actually, better to use .double for exact representation
    // But .double might not be aligned. Let's use .quad with exact bits.
    // 0.2 = 0x3FC999999999999A
    // We'll load with VMOVSD and broadcast.

.section .text
.align 16
.globl jacobi2d
.type jacobi2d, @function

jacobi2d:
    // Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    // Register assignment per plan:
    // RDI: tsteps -> RBX (outer loop counter)
    // RSI: n -> RBP (constant)
    // RDX: A -> R12 (base pointer)
    // RCX: B -> R13 (base pointer)
    movq    %rdi, %rbx            // tsteps
    movq    %rsi, %rbp            // n
    movq    %rdx, %r12            // A base
    movq    %rcx, %r13            // B base

    // Compute row_stride = n * 8 bytes -> R14
    leaq    (%rbp,%rbp,8), %r14   // r14 = n * 8 (since n*8 = n*8, leaq (rbp,rbp,8) = rbp*9? Wait)
    // Actually: leaq (%rbp,%rbp,8) = rbp + rbp*8 = rbp*9. Wrong.
    // Need n * 8. Since n in rbp, do: leaq (,%rbp,8), %r14  -> r14 = rbp * 8
    leaq    (,%rbp,8), %r14       // row_stride = n * 8

    // Compute n_minus_2 = n - 2
    // vec_count = (n-2) / 4, rem_count = (n-2) % 4
    // We'll keep n in RBP, compute n_minus_2 in a register.
    // Let's use R10 for vec_count, R11 for rem_count (caller-saved but we preserve across loops)
    movq    %rbp, %rax
    subq    $2, %rax              // rax = n - 2
    movq    %rax, %r10
    shrq    $2, %r10              // vec_count = (n-2) >> 2
    andq    $3, %rax              // rax = (n-2) & 3
    movq    %rax, %r11            // rem_count

    // Load constant 0.2 into YMM0 (broadcast)
    // Use VMOVSD to load 64-bit from memory to XMM0, then VBROADCASTSD to YMM0
    vmovsd  const_0_2(%rip), %xmm0
    vbroadcastsd %xmm0, %ymm0     // YMM0 = [0.2, 0.2, 0.2, 0.2]

    // Outer loop over tsteps
    // RBX holds tsteps, decrement until zero
    testq   %rbx, %rbx
    jle     .Lend                 // if tsteps <= 0, skip (though tsteps >= 1 per spec)

.Louter_loop:
    // ========== Phase 1: B from A ==========
    // src = A (R12), dst = B (R13)
    // i from 1 to n-2 inclusive
    movq    $1, %r15              // i = 1
    // Loop condition: i <= n-2  -> i < n-1? Actually interior indices 1..n-2 inclusive.
    // So continue while r15 < rbp - 1? Since rbp = n, n-2 = rbp-2. Condition: r15 <= rbp-2.
    // Equivalent to: r15 < rbp-1. We'll compare with rbp, jump if less than rbp-1? 
    // Better: compute limit = n-2 in a register. But we have n in rbp. We can do:
    // cmp %rbp, %r15; jl .Li_loop_phase1  (since r15 goes 1,2,...,n-2; when r15 == n-1, it's not less than n? Wait)
    // If r15 = n-2, then r15 < n (rbp) is true. If r15 = n-1, r15 < n is true but we shouldn't execute.
    // So need r15 <= n-2. Compare r15 with n-1? Let's compute n_minus_1 = n-1 in a register.
    // Actually we can do: cmp %rbp, %r15; jl ... but rbp = n. Loop runs for r15 = 1 to n-2.
    // When r15 = n-2, r15 < n is true. Then increment to n-1, compare n-1 < n true -> would run again. Wrong.
    // So we need limit = n-1? Condition r15 < n-1? Because r15 max = n-2, so r15 < n-1.
    // Let's put n-1 in a register, say R8? But R8 used for byte offset. Use R9? R9 used for counter.
    // We have many registers. Let's use R8 for limit? But R8 used in inner loop. We can compute limit once.
    // Since n is constant, we can compute n_minus_1 = n - 1 and keep in a callee-saved register? 
    // We have R14 (row_stride), R12, R13, RBP, RBX, R15. R10, R11 used for vec/rem counts.
    // We can use R8 for limit_n_minus_1 (n-1) but it's caller-saved. However, we don't call functions, so we can use any register as long as we preserve across outer loop? 
    // Actually, we can just compute the limit each time: lea -1(%rbp), %rax and compare. But that's inside outer loop.
    // Better: keep limit in a register that survives outer loop. Use R10? But R10 holds vec_count. We can recompute vec_count each outer loop? No, it's constant.
    // Let's use R8 for limit = n-1. We'll set it once before outer loop.
    // But plan says R8 used for byte offset in inner loop. That's fine, we can overwrite in inner loop and reset? 
    // Actually, we can compute limit once and store in a callee-saved register. We have R14, R12, R13, RBP, RBX, R15. 
    // Let's use R14 for row_stride, R12, R13 for bases, RBP for n, RBX for tsteps, R15 for i. 
    // We have R10, R11 for vec/rem counts. We can use R8 for limit? But R8 is caller-saved, but we don't call functions, so it's fine as long as we don't expect it preserved across context switches? In user code, caller-saved registers are not guaranteed across function calls, but we don't call functions. So we can use R8, R9, etc. freely.
    // However, the plan says R8: byte offset in inner loop. So we'll use R8 for offset, and for limit we can use another register, say R9? But R9 used for down-counter. 
    // Let's just compute the limit in the i-loop condition by comparing with n-1. We can do:
    //   mov %rbp, %rax; dec %rax; cmp %rax, %r15; jl ...
    // But that's extra instructions. Since n is in RBP, we can do: cmp %rbp, %r15; jne ... no.
    // Let's allocate a register for n_minus_1. We'll use R8 for limit before outer loop, then in inner loop we use R8 for offset, but we need limit again for next i iteration. So we must reload limit each i iteration or keep in another register.
    // Simpler: keep limit in R10? But R10 is vec_count. We can move vec_count to another register? 
    // Actually, we have plenty of registers. Let's use R8 for limit_n_minus_1 (n-1) and keep it. In inner vector loop, we use R9 for counter and R10 for offset? But plan says R8 for offset, R9 for counter. We can swap: use R10 for offset, R9 for counter, R8 for limit. But R10 holds vec_count. We can keep vec_count in R10 and use R11 for rem_count. For offset, we can use a different register, say RAX? But RAX used for base pointers.
    // Let's follow the plan but adjust: 
    //   R8: byte offset (0,32,64...)
    //   R9: down-counter for vector loop
    //   R10: vec_count (constant)
    //   R11: rem_count (constant)
    //   For i-loop limit, we can compute n_minus_1 = n-1 once and store in, say, R14? No, R14 is row_stride.
    //   We can store n_minus_1 in R12? No, R12 is A base.
    //   We can store in R13? No.
    //   We can store in RBP? RBP is n.
    //   We can store in RBX? RBX is tsteps.
    //   We can store in R15? R15 is i.
    //   We have no free callee-saved registers. So we must use a caller-saved register and reload it each outer loop? Or compute on the fly.
    //   Since outer loop runs tsteps times, and i-loop runs n times, computing n-1 each i iteration is cheap: one LEA and one CMP.
    //   Let's do: leaq -1(%rbp), %rax   // rax = n-1
    //   cmp %rax, %r15
    //   jl .Li_loop_phase1
    // That's two instructions per row. Acceptable.

    // But the plan says "CMP R15, RBP; JL .i_loop_phase1". That would be wrong as discussed.
    // We'll implement correct condition.

    // Let's start Phase 1 i-loop
    // We'll use a label .Li_loop_phase1

.Li_loop_phase1:
    // Check if i < n-1 (i <= n-2)
    leaq    -1(%rbp), %rax          // rax = n-1
    cmpq    %rax, %r15
    jge     .Lphase1_done           // if i >= n-1, exit i-loop

    // Compute base pointers (byte addresses)
    // RAX = A[i] + 1*8 = R12 + i*row_stride + 8
    // RCX = A[i-1] + 8 = RAX - row_stride
    // RDX = A[i+1] + 8 = RAX + row_stride
    // RSI = B[i] + 8 = R13 + i*row_stride + 8

    // Compute i * row_stride: since row_stride in R14, i in R15
    // Use LEA: leaq (%r12,%r15,8), %rax? But row_stride is n*8, not 8. So we need scaled index by row_stride? 
    // Actually, row_stride is in bytes. So address of A[i][j] = R12 + i*row_stride + j*8.
    // For j=1: offset = i*row_stride + 8.
    // We can compute: leaq 8(%r12,%r15,8), %rax? No, that would be R12 + R15*8 + 8, but row_stride is n*8, not 8.
    // We need to multiply i by row_stride. Since row_stride is not necessarily a power of two, we must use MUL or LEA with scaling? 
    // Scaling in x86 addressing is only 1,2,4,8. So we cannot scale by row_stride directly.
    // We must compute i * row_stride in a register.
    // Let's use RAX for this computation.
    // movq %r15, %rax
    // imulq %r14, %rax        // rax = i * row_stride
    // Then add base and 8.
    // But we also need RAX for A[i]+1. So:
    // movq %r15, %rax
    // imulq %r14, %rax
    // addq %r12, %rax
    // addq $8, %rax           // rax = A[i] + 8
    // Then RCX = RAX - R14
    // RDX = RAX + R14
    // Similarly for RSI: same i*row_stride + R13 + 8.
    // We can compute i*row_stride once in a register, say R10? But R10 holds vec_count. We can use a temporary register.
    // Let's use RAX for i*row_stride, then compute pointers.
    // We'll need RAX for src_i, RCX for src_im1, RDX for src_ip1, RSI for dst_i.
    // So:
    movq    %r15, %rax
    imulq   %r14, %rax          // rax = i * row_stride
    leaq    8(%r12,%rax), %rax  // rax = A + i*row_stride + 8 = &A[i][1]
    leaq    -8(%rax,%r14), %rcx // rcx = rax - row_stride + 8? Wait: rax = A[i][1]. A[i-1][1] = A[i][1] - row_stride. So rcx = rax - r14.
    // Actually: A[i-1][1] = base + (i-1)*row_stride + 8 = (base + i*row_stride + 8) - row_stride = rax - r14.
    leaq    (%rax,%r14), %rdx   // rdx = rax + r14 = A[i+1][1]
    leaq    8(%r13,%rax), %rsi  // rsi = B + i*row_stride + 8? Wait, rax already has i*row_stride + A_base? No, rax = A_base + i*row_stride + 8.
    // But B base is R13. So B[i][1] = R13 + i*row_stride + 8.
    // We have i*row_stride in %rax? No, %rax now holds A[i][1]. We lost i*row_stride.
    // Better: keep i*row_stride in a register. Let's use R8 for i*row_stride? But R8 used for offset later. We can compute i*row_stride in R8, then use it for both.
    // Let's restructure:
    //   movq %r15, %r8
    //   imulq %r14, %r8         // r8 = i * row_stride
    //   leaq 8(%r12,%r8), %rax  // rax = A[i] + 8
    //   leaq (%rax,%r14), %rdx  // rdx = A[i+1] + 8
    //   leaq -8(%rax,%r14), %rcx? Actually A[i-1]+8 = A[i]+8 - row_stride = rax - r14.
    //   leaq -8(%rax,%r14), %rcx is rax - r14 - 8? No, leaq -8(%rax,%r14) = rax + r14 - 8. Wrong.
    //   Just do: leaq (%rax,%r14), %rdx for i+1; leaq -8(%rax), %rcx? No.
    //   Let's do:
    //   leaq 8(%r12,%r8), %rax  // A[i][1]
    //   leaq -8(%rax,%r14), %rcx? Wait, addressing: disp(base,index,scale). We want rax - r14. So leaq -8(%rax,%r14) is not right.
    //   Simpler: leaq (%rax,%r14), %rdx  // i+1
    //   leaq -8(%rax,%r14), %rcx? No.
    //   Use sub: movq %rax, %rcx; subq %r14, %rcx.
    //   Or: leaq -8(%rax), %rcx? That would be rax-8, not rax - row_stride.
    //   Let's just use sub instructions.

    // Let's follow plan: RAX = src_i, RCX = src_im1, RDX = src_ip1, RSI = dst_i.
    // We'll compute i*row_stride in a temporary register, say R10? But R10 is vec_count. We can spill vec_count to stack? No.
    // We have R9 free? R9 used for counter. We can use R9 for i*row_stride, then overwrite with counter.
    // Or we can compute i*row_stride each time in RAX, then copy to RCX,RDX,RSI with adjustments.
    // Since we need RAX for src_i, we can do:
    //   movq %r15, %rax
    //   imulq %r14, %rax          // rax = i*row_stride
    //   addq %r12, %rax           // rax = A + i*row_stride
    //   addq $8, %rax             // rax = A[i] + 8
    //   movq %rax, %rcx
    //   subq %r14, %rcx           // rcx = A[i-1] + 8
    //   movq %rax, %rdx
    //   addq %r14, %rdx           // rdx = A[i+1] + 8
    //   leaq 8(%r13,%rax), %rsi? No, rax is A[i]+8, not i*row_stride.
    //   We lost i*row_stride. So we need to keep it.
    //   Let's keep i*row_stride in R8 (which we will later use for offset). We can compute offset from 0 each vector loop, so we can reuse R8.
    //   So:
    //   movq %r15, %r8
    //   imulq %r14, %r8           // r8 = i*row_stride
    //   leaq 8(%r12,%r8), %rax    // rax = A[i] + 8
    //   leaq 8(%r13,%r8), %rsi    // rsi = B[i] + 8
    //   leaq (%rax,%r14), %rdx    // rdx = A[i+1] + 8
    //   leaq -8(%rax,%r14), %rcx? No, leaq -8(%rax,%r14) = rax + r14 - 8.
    //   For rcx = A[i-1] + 8 = A[i] + 8 - row_stride = rax - r14.
    //   We can do: leaq (%rax,%r14), %rdx; then movq %rax, %rcx; subq %r14, %rcx.
    //   Or use LEA with negative displacement: leaq -8(%rax,%r14) is not rax - r14.
    //   Actually, LEA can do base + index*scale + disp. So to get rax - r14, we can do leaq -8(%rax,%r14) if we set scale=1? No, scale is 1,2,4,8. r14 is register, scale=1: base + index + disp. So leaq (%rax,%r14) = rax + r14. leaq -8(%rax,%r14) = rax + r14 - 8.
    //   We want rax - r14. That's not directly encodable. So use SUB.

    // Let's do:
    //   movq %r15, %r8
    //   imulq %r14, %r8           // r8 = i*row_stride
    //   leaq 8(%r12,%r8), %rax    // rax = &A[i][1]
    //   leaq 8(%r13,%r8), %rsi    // rsi = &B[i][1]
    //   movq %rax, %rcx
    //   subq %r14, %rcx           // rcx = &A[i-1][1]
    //   movq %rax, %rdx
    //   addq %r14, %rdx           // rdx = &A[i+1][1]

    // Then vector loop uses R8 for byte offset? But R8 now holds i*row_stride. We need a separate offset register for inner loop (0,32,64...). 
    // We can use another register for inner offset, say R9? But R9 used for counter. We can use R10? R10 is vec_count. 
    // Actually, we can compute the base pointers without keeping i*row_stride in a register that conflicts. 
    // Let's use R9 for i*row_stride. Then R8 for inner offset. R9 will be overwritten by counter? We can save counter in another register.
    // We have many registers: R8,R9,R10,R11,R12,R13,R14,R15,RBP,RBX,RAX,RCX,RDX,RSI,RDI.
    // Let's assign:
    //   R8: inner byte offset (0,32,64...)
    //   R9: down-counter for vector loop
    //   R10: vec_count (constant)
    //   R11: rem_count (constant)
    //   For i*row_stride, we can use a temporary register, say RAX, then compute pointers and discard.
    //   But we need i*row_stride for both A and B bases. We can compute it once per row in a register that we don't need later in the row. 
    //   We can use RDI? RDI is free (was tsteps, now in RBX). So use RDI for i*row_stride.
    //   Or use R10? But R10 is vec_count, we can reload vec_count from memory? No, we can keep vec_count in R10 and use another register for i*row_stride. 
    //   Let's use RDI for i*row_stride. It's caller-saved but we don't call functions.
    //   So:
    //     movq %r15, %rdi
    //     imulq %r14, %rdi        // rdi = i*row_stride
    //     leaq 8(%r12,%rdi), %rax // rax = A[i]+8
    //     leaq 8(%r13,%rdi), %rsi // rsi = B[i]+8
    //     movq %rax, %rcx
    //     subq %r14, %rcx         // rcx = A[i-1]+8
    //     movq %rax, %rdx
    //     addq %r14, %rdx         // rdx = A[i+1]+8
    //   Then vector loop uses R8 for offset, R9 for counter.
    //   This is clean.

    // Let's implement Phase 1 with this register assignment.

    // But note: the plan says R8: byte offset, R9: down-counter. We'll follow that.
    // We'll use RDI for i*row_stride (temporary).

    // --- Phase 1 i-loop body ---
    movq    %r15, %rdi            // i
    imulq   %r14, %rdi            // rdi = i * row_stride
    leaq    8(%r12,%rdi), %rax    // rax = A[i] + 8 (center row)
    leaq    8(%r13,%rdi), %rsi    // rsi = B[i] + 8 (destination)
    movq    %rax, %rcx
    subq    %r14, %rcx            // rcx = A[i-1] + 8 (up row)
    movq    %rax, %rdx
    addq    %r14, %rdx            // rdx = A[i+1] + 8 (down row)

    // Vector loop
    testq   %r10, %r10            // vec_count
    jz      .Lphase1_remainder    // if zero, skip to remainder

    movq    %r10, %r9             // r9 = vec_count (down-counter)
    xorq    %r8, %r8              // r8 = byte offset = 0

.Lvec_loop_phase1:
    // Load 4 doubles from center, left, right, up, down
    // Center: [rax + r8]
    vmovupd (%rax,%r8), %ymm1     // center
    // Left: [rax + r8 - 8]
    vmovupd -8(%rax,%r8), %ymm2   // left
    // Right: [rax + r8 + 8]
    vmovupd 8(%rax,%r8), %ymm3    // right
    // Up: [rcx + r8]
    vmovupd (%rcx,%r8), %ymm4     // up
    // Down: [rdx + r8]
    vmovupd (%rdx,%r8), %ymm5     // down

    // Sum: center + left + right + up + down
    vaddpd  %ymm2, %ymm1, %ymm6   // ymm6 = center + left
    vaddpd  %ymm3, %ymm6, %ymm6   // + right
    vaddpd  %ymm4, %ymm6, %ymm6   // + up
    vaddpd  %ymm5, %ymm6, %ymm6   // + down

    // Multiply by 0.2
    vmulpd  %ymm0, %ymm6, %ymm6   // ymm6 *= 0.2

    // Store to B[i] + offset
    vmovupd %ymm6, (%rsi,%r8)

    // Next vector
    addq    $32, %r8              // offset += 32 bytes (4 doubles)
    decq    %r9
    jnz     .Lvec_loop_phase1

.Lphase1_remainder:
    testq   %r11, %r11            // rem_count
    jz      .Lphase1_row_done

    movq    %r11, %r9             // r9 = rem_count
    // r8 already holds current byte offset (multiple of 32)
.Lscalar_loop_phase1:
    // Load scalar doubles
    vmovsd  (%rax,%r8), %xmm1     // center
    vmovsd  -8(%rax,%r8), %xmm2   // left
    vaddsd  %xmm2, %xmm1, %xmm1   // center + left
    vmovsd  8(%rax,%r8), %xmm2    // right
    vaddsd  %xmm2, %xmm1, %xmm1   // + right
    vmovsd  (%rcx,%r8), %xmm2     // up
    vaddsd  %xmm2, %xmm1, %xmm1   // + up
    vmovsd  (%rdx,%r8), %xmm2     // down
    vaddsd  %xmm2, %xmm1, %xmm1   // + down

    // Multiply by 0.2 (low 64 bits of ymm0)
    vmulsd  %xmm0, %xmm1, %xmm1   // xmm1 *= 0.2

    // Store
    vmovsd  %xmm1, (%rsi,%r8)

    addq    $8, %r8
    decq    %r9
    jnz     .Lscalar_loop_phase1

.Lphase1_row_done:
    incq    %r15                  // i++
    jmp     .Li_loop_phase1       // next row

.Lphase1_done:
    // ========== Phase 2: A from B ==========
    // src = B (R13), dst = A (R12)
    // Identical structure, swap roles of R12 and R13 in base pointers.
    movq    $1, %r15              // i = 1

.Li_loop_phase2:
    leaq    -1(%rbp), %rax        // rax = n-1
    cmpq    %rax, %r15
    jge     .Lphase2_done

    // Compute base pointers for B (src) and A (dst)
    movq    %r15, %rdi
    imulq   %r14, %rdi            // rdi = i * row_stride
    leaq    8(%r13,%rdi), %rax    // rax = B[i] + 8 (center row)
    leaq    8(%r12,%rdi), %rsi    // rsi = A[i] + 8 (destination)
    movq    %rax, %rcx
    subq    %r14, %rcx            // rcx = B[i-1] + 8 (up)
    movq    %rax, %rdx
    addq    %r14, %rdx            // rdx = B[i+1] + 8 (down)

    // Vector loop
    testq   %r10, %r10
    jz      .Lphase2_remainder

    movq    %r10, %r9
    xorq    %r8, %r8

.Lvec_loop_phase2:
    vmovupd (%rax,%r8), %ymm1     // center
    vmovupd -8(%rax,%r8), %ymm2   // left
    vmovupd 8(%rax,%r8), %ymm3    // right
    vmovupd (%rcx,%r8), %ymm4     // up
    vmovupd (%rdx,%r8), %ymm5     // down

    vaddpd  %ymm2, %ymm1, %ymm6
    vaddpd  %ymm3, %ymm6, %ymm6
    vaddpd  %ymm4, %ymm6, %ymm6
    vaddpd  %ymm5, %ymm6, %ymm6

    vmulpd  %ymm0, %ymm6, %ymm6

    vmovupd %ymm6, (%rsi,%r8)

    addq    $32, %r8
    decq    %r9
    jnz     .Lvec_loop_phase2

.Lphase2_remainder:
    testq   %r11, %r11
    jz      .Lphase2_row_done

    movq    %r11, %r9

.Lscalar_loop_phase2:
    vmovsd  (%rax,%r8), %xmm1
    vmovsd  -8(%rax,%r8), %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  8(%rax,%r8), %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  (%rcx,%r8), %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  (%rdx,%r8), %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1

    vmulsd  %xmm0, %xmm1, %xmm1

    vmovsd  %xmm1, (%rsi,%r8)

    addq    $8, %r8
    decq    %r9
    jnz     .Lscalar_loop_phase2

.Lphase2_row_done:
    incq    %r15
    jmp     .Li_loop_phase2

.Lphase2_done:
    // Decrement tsteps counter
    decq    %rbx
    jnz     .Lououter_loop        // jump to outer loop if tsteps > 0

.Lend:
    // Epilogue: restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

// Note: The constant 0.2 in .rodata needs to be defined as a double.
// We used .long .long but that's two 32-bit words. Let's fix .rodata section.
// Actually, we used vmovsd const_0_2(%rip), %xmm0 which loads 64 bits from memory.
// We should define const_0_2 as .quad 0x3FC999999999999A
// Let's adjust the .rodata section above.

// Also, note that the outer loop label is .Lououter_loop but we used .Louuter_loop? 
// In code above: .Lououter_loop: (start of outer loop) and at bottom: jnz .Lououter_loop
// But I wrote .Louuter_loop at the bottom? Let's check: 
// The label at top of outer loop: I didn't put a label! I started with .Li_loop_phase1 after setting up.
// Actually, the outer loop should encompass both phases. So we need a label at the beginning of Phase 1.
// Let's restructure: 
// .Lououter_loop:
//   Phase 1
//   Phase 2
//   dec rbx; jnz .Lououter_loop
// I missed the label at the start of outer loop. In the code above, after loading constants, we go directly to Phase 1 i-loop setup.
// Then at .Lphase2_done we dec rbx and jnz .Lououter_loop. But .Lououter_loop is not defined.
// We need to define .Lououter_loop before Phase 1.
// Let's fix in final code.

// Also, the constant loading: we used vmovsd const_0_2(%rip), %xmm0. 
// The .rodata section should have the 64-bit constant.
// Let's write the complete corrected code.

// One more thing: In vector loop, we used vmovupd for loads and stores. That's unaligned, fine.
// But we used vmovupd -8(%rax,%r8), %ymm2 for left. This loads 32 bytes starting at address -8 relative to center.
// That means it loads elements j-1, j, j+1, j+2? Actually center is at j, j+1, j+2, j+3 (4 doubles).
// Left should be j-1, j, j+1, j+2. So loading from center-8 gives exactly that.
// Right should be j+1, j+2, j+3, j+4. Loading from center+8 gives that.
// Up and down are same columns: center addresses.
// This is correct for interior points because we start at j=1 (offset 8 from row start). 
// For j=1, left is j=0 (border), which is valid because border is not written but read.
// For j=n-2, right is j=n-1 (border), valid.
// The vector loop processes 4 elements at a time. The last vector may include j=n-2, n-1? 
// But we only process interior points 1..n-2. If n-2 is not multiple of 4, the remainder loop handles the last 1-3 elements.
// The vector loop processes full vectors of 4. The last vector's elements are all <= n-2? 
// Since vec_count = (n-2)/4, the vector loop processes exactly vec_count * 4 elements, which is <= n-2.
// The last vector starts at offset (vec_count-1)*32 + 8? Actually offset starts at 0 for first vector (j=1..4), then 32 for j=5..8, etc.
// The last vector covers j = vec_count*4 - 3? Wait: vec_count = floor((n-2)/4). So vec_count*4 <= n-2.
// The vector loop processes j = 1,2,3,4 then 5,6,7,8 ... up to vec_count*4.
// Since vec_count*4 <= n-2, the maximum j in vector loop is vec_count*4 which is <= n-2.
// For that last vector, right neighbor is j+1 = vec_count*4+1 which could be n-1 (border) if vec_count*4 == n-2? 
// If vec_count*4 == n-2, then j = n-2, right neighbor is n-1 (border). That's fine, we read border.
// If vec_count*4 < n-2, then right neighbor is interior. Also fine.
// So vector loop is safe.
// Remainder loop handles remaining j from vec_count*4+1 to n-2. Each iteration does one j.
// For those, left/right/up/down are all valid reads (borders or interior).
// Good.

// Now, the constant 0.2: we need to ensure it's correctly represented.
// 0.2 in double: 0x3FC999999999999A
// We'll define in .rodata as .quad 0x3FC999999999999A

// Let's produce the final .S file with all corrections.
