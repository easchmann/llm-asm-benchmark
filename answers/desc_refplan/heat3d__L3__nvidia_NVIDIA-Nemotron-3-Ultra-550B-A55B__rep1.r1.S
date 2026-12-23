.section .rodata
.align 32
c_0_125:
    .quad 0x3fc0000000000000   # 0.125 as double

.section .text
.global heat3d
.type heat3d, @function
heat3d:
    # Save callee-saved registers
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    # Allocate 16 bytes on stack for n_minus_2 and vector_end (keeps stack 16-byte aligned)
    sub     $16, %rsp

    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    # Compute constants: r15 = 8*n*n, r12 = 8*n
    mov     %rsi, %r15
    imul    %rsi, %r15
    shl     $3, %r15                # r15 = 8*n*n

    mov     %rsi, %r12
    shl     $3, %r12                # r12 = 8*n

    # Compute n_minus_2 = n-2 and vector_end = 1 + ((n-2) & -4)
    mov     %rsi, %r11
    sub     $2, %r11                # r11 = n-2
    mov     %r11, (%rsp)            # store n_minus_2
    and     $-4, %r11               # (n-2) & -4
    add     $1, %r11                # r11 = vector_end
    mov     %r11, 8(%rsp)           # store vector_end

    shl     $1, %rdi                # rdi = 2 * tsteps (half-step count)

    # Load 0.125 into ymm15 (broadcast)
    vbroadcastsd c_0_125(%rip), %ymm15

.half_step_loop:
    # rdx = source base, rcx = dest base
    # Load vector_end for this half-step
    mov     8(%rsp), %r11           # r11 = vector_end
    # Initialize i counter (down from n-2)
    mov     (%rsp), %r8             # r8 = n-2
    # Initialize line pointers for i=1, j=0
    lea     (%rdx,%r15), %rax       # rax = source + 8*n*n (i=1 plane, j=0)
    lea     (%rcx,%r15), %r14       # r14 = dest   + 8*n*n

.i_loop:
    # Move to j=1
    add     %r12, %rax
    add     %r12, %r14
    # Initialize j counter (down from n-2)
    mov     (%rsp), %r9             # r9 = n-2

.j_loop:
    # Compute neighbor line pointers
    mov     %rax, %rbx
    sub     %r15, %rbx              # rbx = i-1 line
    lea     (%rax,%r15), %rbp       # rbp = i+1 line
    mov     %rax, %r13
    sub     %r12, %r13              # r13 = j-1 line
    lea     (%rax,%r12), %rsi       # rsi = j+1 line

    # Vector part: k from 1 while k < vector_end, step 4
    mov     $1, %r10                # r10 = k = 1
    cmp     %r11, %r10
    jge     .scalar_part

.vector_loop:
    # Load centre (c) from source line
    vmovupd (%rax,%r10,8), %ymm0
    # Load i+1 and i-1 lines
    vmovupd (%rbp,%r10,8), %ymm1
    vmovupd (%rbx,%r10,8), %ymm2
    # d_i = (i+1 + i-1) - 2*c
    vaddpd  %ymm2, %ymm1, %ymm1
    vsubpd  %ymm0, %ymm1, %ymm1
    vsubpd  %ymm0, %ymm1, %ymm1
    # Load j+1 and j-1 lines
    vmovupd (%rsi,%r10,8), %ymm2
    vmovupd (%r13,%r10,8), %ymm3
    # d_j = (j+1 + j-1) - 2*c
    vaddpd  %ymm3, %ymm2, %ymm2
    vsubpd  %ymm0, %ymm2, %ymm2
    vsubpd  %ymm0, %ymm2, %ymm2
    # Load k+1 and k-1
    vmovupd 8(%rax,%r10,8), %ymm3
    vmovupd -8(%rax,%r10,8), %ymm4
    # d_k = (k+1 + k-1) - 2*c
    vaddpd  %ymm4, %ymm3, %ymm3
    vsubpd  %ymm0, %ymm3, %ymm3
    vsubpd  %ymm0, %ymm3, %ymm3
    # Sum d_i + d_j + d_k
    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm3, %ymm1, %ymm1
    # Multiply by 0.125
    vmulpd  %ymm15, %ymm1, %ymm1
    # Add to centre
    vaddpd  %ymm1, %ymm0, %ymm0
    # Store to destination
    vmovupd %ymm0, (%r14,%r10,8)

    add     $4, %r10
    cmp     %r11, %r10
    jl      .vector_loop

.scalar_part:
    # Prepare scalar loop limit: n-1 = n_minus_2 + 1
    mov     (%rsp), %r11
    add     $1, %r11                # r11 = n-1 (scalar limit)

.scalar_loop:
    cmp     %r11, %r10
    jge     .end_k_loop

    # Load centre (c)
    vmovsd  (%rax,%r10,8), %xmm0
    # i+1, i-1
    vmovsd  (%rbp,%r10,8), %xmm1
    vmovsd  (%rbx,%r10,8), %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vsubsd  %xmm0, %xmm1, %xmm1
    vsubsd  %xmm0, %xmm1, %xmm1     # d_i
    # j+1, j-1
    vmovsd  (%rsi,%r10,8), %xmm2
    vmovsd  (%r13,%r10,8), %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vsubsd  %xmm0, %xmm2, %xmm2
    vsubsd  %xmm0, %xmm2, %xmm2     # d_j
    # k+1, k-1
    vmovsd  8(%rax,%r10,8), %xmm3
    vmovsd  -8(%rax,%r10,8), %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
    vsubsd  %xmm0, %xmm3, %xmm3
    vsubsd  %xmm0, %xmm3, %xmm3     # d_k
    # Sum and scale
    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm3, %xmm1, %xmm1
    vmulsd  %xmm15, %xmm1, %xmm1    # multiply by 0.125
    vaddsd  %xmm1, %xmm0, %xmm0
    # Store
    vmovsd  %xmm0, (%r14,%r10,8)

    inc     %r10
    jmp     .scalar_loop

.end_k_loop:
    # Advance to next j
    add     %r12, %rax
    add     %r12, %r14
    dec     %r9
    jnz     .j_loop

    # Advance to next i (from j=n-1 to next i's j=0)
    add     %r12, %rax
    add     %r12, %r14
    dec     %r8
    jnz     .i_loop

    # Swap source and dest bases for next half-step
    xchg    %rdx, %rcx
    dec     %rdi
    jnz     .half_step_loop

    # Restore stack and registers
    add     $16, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    vzeroupper
    ret

.size heat3d, .-heat3d
