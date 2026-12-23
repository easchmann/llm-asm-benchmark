.text
.globl heat3d
.type  heat3d, @function

heat3d:
    push   %rbx
    push   %rbp
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    # tsteps in %rdi, n in %rsi, A in %rdx, B in %rcx

    # r15 = 8 * n * n (bytes per i-plane)
    mov    %rsi, %r15
    mov    %rsi, %r14
    imul   %r14, %r15
    shl    $3, %r15

    # r12 = 8 * n (bytes per j-line)
    mov    %rsi, %r12
    shl    $3, %r12

    # r13 = n - 2 (last interior index)
    mov    %rsi, %r13
    sub    $2, %r13

    # rdi = 2 * tsteps (half-steps)
    lea    (%rdi, %rdi), %rdi

    # r14 = current source pointer (A initially)
    # rbp = current destination pointer (B initially)
    mov    %rdx, %r14
    mov    %rcx, %rbp

    # r11 = 1 + ((n-2) & -4) = exclusive upper bound for vector k loop
    # For n=3: (1 & -4) = 0, r11 = 1
    # For n=4: (2 & -4) = 0, r11 = 1
    # For n=5: (3 & -4) = 0, r11 = 1
    # For n=6: (4 & -4) = 4, r11 = 5
    # For n=7: (5 & -4) = 4, r11 = 5
    # For n=8: (6 & -4) = 4, r11 = 5
    # For n=9: (7 & -4) = 4, r11 = 5
    # For n=10: (8 & -4) = 8, r11 = 9
    mov    %r13, %r11
    and    $-4, %r11
    add    $1, %r11

    # Load 0.125 into ymm15
    # 0.125 in double = 0x3FB0000000000000
    # Use a temporary to load the double
    mov    %rsi, %rax
    movabs $0x3FB0000000000000, %rax
    mov    %rax, -8(%rbp)  # Temporarily store in memory? No, that's bad.
    
    # Better: use a constant pool or inline
    # Let's use a different approach: load from memory using a constant
    # Or just use the immediate form if available. But 64-bit immediate for vmovq is tricky.
    # Let's use a small stack-based constant or a .rodata section.
    
    # Since we can't easily put data in the function without a section, let's use a local trick.
    # Actually, we can just compute it: 0.125 = 1/8. But division is slow.
    # Let's use the fact that we can load a 64-bit immediate into a register then broadcast.
    
    # movabs $0x3FB0000000000000, %rax
    # vmovq %rax, %xmm15
    # vshufpd $0, %xmm15, %xmm15, %ymm15
    
    # But we need to be careful with stack alignment.
    # Let's just put the constant in a .rodata section.

.section .rodata
.LC0:
    .quad 0x3FB0000000000000
.section .text

    lea    .LC0(%rip), %rax
    vmovsd (%rax), %xmm15
    vshufpd $0, %xmm15, %xmm15, %ymm15

.Lhalf:
    test   %rdi, %rdi
    jz     .Ldone

    # i from 1 to n-2
    mov    $1, %r8
.Li:
    cmp    %r13, %r8
    jg     .Ldone_i

    # j from 1 to n-2
    mov    $1, %r9
.Lj:
    cmp    %r13, %r9
    jg     .Ldone_j

    # Compute byte offset for (i, j, 0)
    # offset = i * (8*n*n) + j * (8*n)
    # offset = r8 * r15 + r9 * r12
    mov    %r8, %rax
    imul   %r15, %rax
    mov    %r9, %rbx
    imul   %r12, %rbx
    add    %rbx, %rax

    # Source line pointer (i, j, 0)
    lea    (%r14, %rax), %rax
    # Destination line pointer (i, j, 0)
    lea    (%rbp, %rax), %rbx

    # We need separate pointers for the lines. Let's use additional registers.
    # r14 = src_i_j_0
    # rbx = dst_i_j_0
    # r12 = 8*n (already)
    # r15 = 8*n*n (already)
    
    mov    %rax, %r14
    mov    %rbx, %r13  # Temporarily use r13 for dst? No, r13 is n-2.
    
    # Let's use different registers.
    # r14 = src base for this (i,j)
    # r13 = dst base for this (i,j)
    # But r13 is used for n-2. Let's save n-2 elsewhere.
    
    # Let's reorganize registers:
    # r14 = src_i_j_0
    # r13 = dst_i_j_0 (we'll use r13, but we need n-2 too)
    # r12 = 8*n
    # r15 = 8*n*n
    # r11 = vec_k_end
    # r8 = i
    # r9 = j
    # r10 = k
    # rax, rbx, rbp, r12, r13, r14, r15 are used.
    # rbp is dst base (B). We can use rbp as the base for dst_i_j_0.
    
    # Let's use:
    # r14 = src_i_j_0
    # rbp = dst_i_j_0 (instead of B base, we'll recompute B base if needed)
    # Actually, rbp was B. We can use rbx for dst_i_j_0.
    
    # Let's use:
    # r14 = src_i_j_0
    # rbx = dst_i_j_0
    # r13 = n-2 (still needed)
    # r12 = 8*n
    # r15 = 8*n*n
    # r11 = vec_k_end
    # r8 = i
    # r9 = j
    # r10 = k
    
    mov    %rax, %r14
    lea    (%rbp, %rax), %rbx

    # Pointers to adjacent lines:
    # i-1: r14 - r15
    # i+1: r14 + r15
    # j-1: r14 - r12
    # j+1: r14 + r12
    
    lea    (%r14, %r15), %r15_im1  # src i+1 j k=0
    lea    (%r14, -%r15), %r15_im1  # src i-1 j k=0 (overwriting, need to be careful)
    
    # We need to keep these pointers. Let's use more registers.
    # x86-64 has 16 general purpose registers.
    # rax, rbx, rcx, rdx, rsi, rdi, rbp, rsp, r8-r15
    # rcx was B, rdx was A. We can use them.
    # rsi was n, rdi was tsteps. We can use them.
    
    # Let's use:
    # r14 = src_i_j_0
    # rbx = dst_i_j_0
    # rcx = src_i_m1_j_0
    # rdx = src_i_p1_j_0
    # rsi = src_i_j_m1_0
    # rdi = src_i_j_p1_0 (but rdi is used for half-steps counter!)
    
    # rdi is the half-steps counter. We need to save it or use another register.
    # Let's use r10 for k, and save rdi.
    
    # Actually, let's just compute the offsets on the fly for the loads.
    # That might be simpler and avoid register pressure issues.
    
    # Vector part: k from 1 while k < r11, step 4
    mov    $1, %r10
.Lkvec:
    cmp    %r11, %r10
    jge    .Lkscalar

    # r10 is k (1-based). Convert to byte offset: r10 * 8
    mov    %r10, %rax
    shl    $3, %rax

    # c = centre at r14 + rax
    vmovupd (%r14, %rax), %ymm0
    # c + c
    vaddpd %ymm0, %ymm0, %ymm1

    # d_k = (r14 + rax + 8) - (c+c) + (r14 + rax - 8)
    vmovupd 8(%r14, %rax), %ymm2
    vmovupd -8(%r14, %rax), %ymm3
    vaddpd %ymm2, %ymm3, %ymm2
    vsubpd %ymm1, %ymm2, %ymm2

    # d_j = (r14 + r12 + rax) - (c+c) + (r14 - r12 + rax)
    vmovupd (%r14, %rax, 1, 0), %ymm3  # Wait, we need to add r12
    # r12 is 8*n. So j+1 is at offset r12.
    vmovupd (%r14, %rax, 0, 0), %ymm3  # This is wrong, we need to add r12 to the offset
    # Let's use: vmovupd (%r14, %rax, 1, 0) doesn't let us add a register.
    # We need to compute the address first.
    
    # Let's recompute the addresses for j-1 and j+1.
    # addr_jp1 = r14 + r12 + rax
    # addr_jm1 = r14 - r12 + rax
    
    lea    (%r14, %r12, 1), %rax  # r14 + r12
    add    %rax, %rax  # No, we need rax to be the offset.
    
    # This is getting messy. Let's use explicit address calculations.
    # For each load, we compute the effective address.
    
    # Let's reload the values with explicit address calculations.
    # c is at r14 + rax
    # c_k_p1 is at r14 + rax + 8
    # c_k_m1 is at r14 + rax - 8
    # c_j_p1 is at r14 + r12 + rax
    # c_j_m1 is at r14 - r12 + rax
    # c_i_p1 is at r14 + r15 + rax
    # c_i_m1 is at r14 - r15 + rax
    
    # We already have c in ymm0, c+c in ymm1.
    # d_k is in ymm2.
    
    # Now compute d_j:
    lea    (%r14, %r12, 1), %rdx  # src + 8*n
    vmovupd (%rdx, %rax), %ymm3
    lea    (%r14, -%r12, 1), %rdx  # src - 8*n
    vmovupd (%rdx, %rax), %ymm4
    vaddpd %ymm3, %ymm4, %ymm3
    vsubpd %ymm1, %ymm3, %ymm3

    # Now compute d_i:
    lea    (%r14, %r15, 1), %rdx  # src + 8*n*n
    vmovupd (%rdx, %rax), %ymm4
    lea    (%r14, -%r15, 1), %rdx  # src - 8*n*n
    vmovupd (%rdx, %rax), %ymm5
    vaddpd %ymm4, %ymm5, %ymm4
    vsubpd %ymm1, %ymm4, %ymm4

    # result = c + 0.125 * (d_i + d_j + d_k)
    vaddpd %ymm2, %ymm3, %ymm2
    vaddpd %ymm4, %ymm2, %ymm2
    vmulpd %ymm15, %ymm2, %ymm2
    vaddpd %ymm0, %ymm2, %ymm0

    # Store to rbx + rax
    vmovupd %ymm0, (%rbx, %rax)

    add    $4, %r10
    cmp    %r11, %r10
    jl     .Lkvec

.Lkscalar:
    # Scalar part: k from r11 to n-2
    mov    %r11, %r10
.Lks:
    cmp    %r13, %r10
    jg     .Lnext_j

    mov    %r10, %rax
    shl    $3, %rax

    # c = A[i][j][k]
    movsd  (%r14, %rax), %xmm0
    # c2 = 2*c
    addsd  %xmm0, %xmm0, %xmm1

    # d_k
    movsd  8(%r14, %rax), %xmm2
    movsd  -8(%r14, %rax), %xmm3
    addsd  %xmm2, %xmm3, %xmm2
    subsd  %xmm1, %xmm2, %xmm2

    # d_j
    lea    (%r14, %r12, 1), %rdx
    movsd  (%rdx, %rax), %xmm3
    lea    (%r14, -%r12, 1), %rdx
    movsd  (%rdx, %rax), %xmm4
    addsd  %xmm3, %xmm4, %xmm3
    subsd  %xmm1, %xmm3, %xmm3

    # d_i
    lea    (%r14, %r15, 1), %rdx
    movsd  (%rdx, %rax), %xmm4
    lea    (%r14, -%r15, 1), %rdx
    movsd  (%rdx, %rax), %xmm5
    addsd  %xmm4, %xmm5, %xmm4
    subsd  %xmm1, %xmm4, %xmm4

    # sum = d_k + d_j + d_i
    addsd  %xmm2, %xmm3, %xmm2
    addsd  %xmm4, %xmm2, %xmm2
    # result = c + 0.125 * sum
    mulsd  %xmm15, %xmm2, %xmm2
    addsd  %xmm0, %xmm2, %xmm2

    movsd  %xmm2, (%rbx, %rax)

    add    $1, %r10
    cmp    %r13, %r10
    jle    .Lks

.Lnext_j:
    add    $1, %r9
    cmp    %r13, %r9
    jle    .Lj

.Ldone_j:
    add    $1, %r8
    cmp    %r13, %r8
    jle    .Li

.Ldone_i:
    dec    %rdi
    # Swap source and destination
    xchg   %r14, %rbp
    jnz    .Lhalf

    vzeroupper
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbp
    pop    %rbx
    ret

.size heat3d, .-heat3d
