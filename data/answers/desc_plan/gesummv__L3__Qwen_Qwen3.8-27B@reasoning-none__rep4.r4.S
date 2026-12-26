    .text
    .globl gesummv
    .type gesummv, @function
    .intel_syntax noprefix

gesummv:
    push   rbp
    push   rbx
    push   r12
    push   r13
    push   r14
    push   r15
    push   r10
    push   r11
    mov    rbp, rsp
    sub    rsp, 16

    # Save x (stack 0) and y (stack 8) relative to current rbp
    # At function entry, after 8 pushes (64 bytes) and sub rsp 16:
    # Original rbp (saved) is at [rbp+64]
    # Stack args start at [rbp+64+8] = [rbp+72]
    # x is first stack arg: [rbp+72]
    # y is second stack arg: [rbp+80]
    
    mov    r10, qword ptr [rbp+72]   # x
    mov    r11, qword ptr [rbp+80]   # y
    mov    r12, rdi                  # n
    mov    r13, rcx                  # A
    mov    r14, r8                   # B
    mov    r15, r9                   # tmp

    # Save alpha and beta to local memory
    mov    qword ptr [rbp-8], rsi    # alpha addr
    mov    qword ptr [rbp-16], rdx   # beta addr

    # Calculate row stride: n * 8
    mov    r8, r12
    shl    r8, 3                     # r8 = n * 8

    # --- Pass 1: tmp[i] = alpha * (A[i] . x) ---
    mov    rbx, r12                  # outer loop count
    mov    r9, r13                   # A row pointer

.pass1_outer:
    mov    rcx, r10                  # x pointer
    mov    rdx, r9                   # A row current pointer
    
    xor    xmm1, xmm1                # scalar accumulator for tail
    xor    ymm0, ymm0                # vector accumulator

    # Vector part of dot product
    mov    r11, r12
    and    r11, -4                   # count multiple of 4
    jz     .pass1_tail_start

.pass1_vec:
    vmovupd ymm2, qword ptr [rcx]
    vmovupd ymm3, qword ptr [rdx]
    vmulpd  ymm2, ymm2, ymm3
    vaddpd  ymm0, ymm0, ymm2
    
    add     rcx, 32
    add     rdx, 32
    sub     r11, 4
    jnz     .pass1_vec

.pass1_tail_start:
    # Tail part
    mov     r11, r12
    and     r11, 3                   # remainder
    jz      .pass1_reduce

.pass1_tail:
    movsd   xmm2, qword ptr [rcx]
    movsd   xmm3, qword ptr [rdx]
    mulsd   xmm2, xmm2, xmm3
    addsd   xmm1, xmm1, xmm2
    
    add     rcx, 8
    add     rdx, 8
    sub     r11, 1
    jnz     .pass1_tail

.pass1_reduce:
    # Horizontal sum of ymm0 (if any vector ops happened, ymm0 has 4 partial sums)
    # If no vector ops, ymm0 is 0, which is correct.
    
    # Move low 128 bits to xmm4, extract high 128 bits to xmm5
    vextractf128 xmm4, ymm0, 0       # xmm4 = ymm0 low
    vextractf128 xmm5, ymm0, 1       # xmm5 = ymm0 high
    vaddpd     xmm4, xmm4, xmm5      # xmm4 = [s0+s2, s1+s3]
    
    # Sum the two elements in xmm4
    # movsd xmm6, xmm4 (low)
    # movhpd xmm6, xmm4, 8 (high) - wait, movhpd src is mem or xmm
    # Easier: 
    movsd   xmm6, xmm4               # xmm6 = s0+s2
    # To get high double from xmm4:
    # We can use shufpd or just extract via memory?
    # Or use vhaddpd
    vhaddpd xmm6, xmm6, xmm6         # xmm6 = [sum, sum]
    
    # Add tail
    addsd    xmm6, xmm6, xmm1        # xmm6 = total dot product
    
    # Scale by alpha
    movsd    xmm7, qword ptr [qword ptr [rbp-8]]  # load alpha
    mulsd    xmm6, xmm6, xmm7
    
    # Store to tmp
    movsd    qword ptr [r15], xmm6
    
    # Advance pointers
    add      r9, r8                  # A += stride
    add      r15, 8                  # tmp += 8
    sub      rbx, 1
    jnz      .pass1_outer

    # --- Pass 2: y[i] = tmp[i] + beta * (B[i] . x) ---
    # Reset tmp pointer
    # We advanced r15 by n*8 in pass 1. So r15 = tmp_base + n*8.
    # tmp_base = r15 - n*8 = r15 - r8 (since r8=n*8)
    sub      r15, r8                 # r15 = tmp base
    
    mov      rbx, r12                # outer loop count
    mov      r9, r14                 # B row pointer
    mov      r11, qword ptr [rbp+80] # y pointer

.pass2_outer:
    mov    rcx, r10                  # x pointer
    mov    rdx, r9                   # B row current pointer
    
    xor    xmm1, xmm1                # scalar accumulator
    xor    ymm0, ymm0                # vector accumulator

    # Vector part
    mov    r12, r12  # careful, r12 is n. We need a temp for count.
    # We are using r12 as n. We can use rbx? No, rbx is outer count.
    # We can use r13? r13 is A base, no longer needed.
    # Let's use r13 as temp count register.
    mov    r13, r12
    and    r13, -4
    jz     .pass2_tail_start

.pass2_vec:
    vmovupd ymm2, qword ptr [rcx]
    vmovupd ymm3, qword ptr [rdx]
    vmulpd  ymm2, ymm2, ymm3
    vaddpd  ymm0, ymm0, ymm2
    
    add     rcx, 32
    add     rdx, 32
    sub     r13, 4
    jnz     .pass2_vec

.pass2_tail_start:
    mov     r13, r12
    and     r13, 3
    jz      .pass2_reduce

.pass2_tail:
    movsd   xmm2, qword ptr [rcx]
    movsd   xmm3, qword ptr [rdx]
    mulsd   xmm2, xmm2, xmm3
    addsd   xmm1, xmm1, xmm2
    
    add     rcx, 8
    add     rdx, 8
    sub     r13, 1
    jnz     .pass2_tail

.pass2_reduce:
    vextractf128 xmm4, ymm0, 0
    vextractf128 xmm5, ymm0, 1
    vaddpd     xmm4, xmm4, xmm5
    vhaddpd    xmm4, xmm4, xmm4     # xmm4 = [sum, sum]
    
    addsd      xmm4, xmm4, xmm1     # total dot
    
    # Scale by beta
    movsd    xmm7, qword ptr [qword ptr [rbp-16]] # load beta
    mulsd    xmm4, xmm4, xmm7
    
    # Load tmp[i]
    movsd    xmm6, qword ptr [r15]
    
    # Add
    addsd    xmm4, xmm4, xmm6
    
    # Store to y
    movsd    qword ptr [r11], xmm4
    
    # Advance pointers
    add      r9, r8                  # B += stride
    add      r15, 8                  # tmp += 8
    add      r11, 8                  # y += 8
    sub      rbx, 1
    jnz      .pass2_outer

    # Epilogue
    vzeroupper
    leave
    ret

    .size gesummv, .-gesummv
