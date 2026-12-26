    .text
    .globl trmm
    .type trmm, @function

trmm:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $16, %rsp

    # Save arguments
    movq    %rdi, %r12         # m
    movq    %rsi, %r15         # n
    # alpha is in xmm0, broadcast to ymm0
    vbroadcastsd %ymm0, %xmm0
    movq    %rdx, %r13         # A
    movq    %rcx, %r14         # B

    # Compute strides: m8 = m*8, n8 = n*8
    movq    %r12, %rax
    salq    $3, %rax
    movq    %rax, %r11         # r11 = m8 (stride for A column)

    xorl    %ebx, %ebx         # i = 0

.LL_outer:
    cmpq    %r12, %rbx
    jge     .LL_exit

    # i = rbx
    # Compute &B[i][0]
    movq    %rbx, %rax
    movq    %r15, %rcx
    imulq   %rax, %rcx
    salq    $3, %rcx
    leaq    (%r14, %rcx), %r10   # r10 = &B[i][0]

    # Number of 4-col vectors: n/4
    movq    %r15, %rax
    shrq    $2, %rax
    movq    %rax, %r8            # r8 = n/4

    xorl    %ecx, %ecx           # jvec = 0

.LL_jvec:
    cmpq    %r8, %rcx
    jge     .LL_jvec_end

    # Offset jvec*32 bytes into row
    movq    %rcx, %r9
    salq    $5, %r9              # *32
    leaq    (%r10, %r9), %r9     # r9 = &B[i][jvec*4]

    # Load B[i][jvec*4 : jvec*4+4]
    vmovupd %ymm4, (%r9)

    # Initialize accumulator to 0
    vpxor   %ymm1, %ymm1

    # k from i+1 to m-1
    movq    %rbx, %rax
    addq    $1, %rax
    cmpq    %r12, %rax
    jge     .LL_scale

    # ptr_A = A + ((i+1)*m + i)*8
    # = A + (i+1)*m8 + i*8
    # But simpler: A + (i+1)*m + i, then *8
    # (i+1)*m + i = i*m + m + i
    # Let me compute: start at A + i, then go to row (i+1): add (i+1)*m*8 - i*8? 
    # Actually A[k][i] for k=i+1: index = (i+1)*m + i
    # ptr_A = A + ((i+1)*m + i) * 8
    movq    %rbx, %rax
    addq    $1, %rax
    imulq   %r12, %rax           # rax = (i+1)*m
    addq    %rbx, %rax           # rax = (i+1)*m + i
    salq    $3, %rax
    leaq    (%r13, %rax), %rdx   # rdx = ptr_A

    # ptr_B = B + (i+1)*n + jvec*4, *8
    # = B + ((i+1)*n + jvec*4) * 8
    # = B + (i+1)*n*8 + jvec*32
    # We have r9 = &B[i][jvec*4] = B + i*n*8 + jvec*32
    # So ptr_B = r9 + n*8
    movq    %r15, %rax
    salq    $3, %rax
    leaq    (%r9, %rax), %r10    # r10 = ptr_B = &B[i+1][jvec*4]

    # k counter
    movq    %rbx, %r11
    addq    $1, %r11
    movq    %r12, %rcx           # save m in rcx for comparison? No, use r12 directly

.LL_kloop:
    cmpq    %r12, %r11
    jge     .LL_kdone

    # Load A[k][i], broadcast to ymm
    vmovsd  %xmm2, (%rdx)
    vbroadcastsd %ymm2, %xmm2

    # Load B[k][jvec*4 : jvec*4+4]
    vmovupd %ymm3, (%r10)

    # Multiply and accumulate
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm1, %ymm2, %ymm1

    # Advance pointers
    leaq    (%rdx, %r11), %rdx   # r11 is m8? No! r11 was reused for k counter
    # I need the m8 stride. Let me use a different register.
    # Recompute: I'll just add m8 which I can compute on the fly
    # Actually I lost m8. Let me store m8 in a callee-saved register or recompute.
    # Better: save m8 in r15? No, r15 is n. Let me use rbx? No, rbx is i.
    # Let me restructure: use r8 for m8? No, r8 is n/4.
    # I'll just recompute m8 each time, or save it. Let me save m8 in a new variable.
    # Actually, I can just use the fact that I have r12 (m) and compute m8 = m*8
    # But that's slow. Let me save m8 properly.

    # Fix: I'll save m8 in %r15 before the outer loop? No, r15 is n.
    # Let me use %r14 for m8? No, r14 is B base.
    # I need to save m8 somewhere. Let me use the stack or a callee-saved reg.
    # Actually, I already have r11 = m8 from the start, but I overwrote it with k counter.
    # Let me use a different register for k counter. Let me use %r8 for k counter.
    # But r8 is n/4. Hmm.

    # Let me restructure more carefully. I'll save m8 in %r15 and put n in a different place.
    # Actually, let me just recompute. It's only a multiply.

    # Recompute m8:
    movq    %r12, %rax
    salq    $3, %rax
    leaq    (%rdx, %rax), %rdx

    # Advance B pointer by n8
    movq    %r15, %rax
    salq    $3, %rax
    leaq    (%r10, %rax), %r10

    # Increment k
    addq    $1, %r11
    jmp     .LL_kloop

.LL_kdone:
    # Add original B[i][j]
    vaddpd  %ymm4, %ymm1, %ymm1

.LL_scale:
    # Scale by alpha
    vmulpd  %ymm0, %ymm1, %ymm1

    # Store back
    vmovupd %ymm1, (%r9)

    addq    $1, %rcx
    jmp     .LL_jvec

.LL_jvec_end:
    # Remainder: n % 4
    movq    %r15, %rax
    andq    $3, %rax
    jz      .LL_next_i
    movq    %rax, %r8            # r8 = remainder count

    # Position: &B[i][(n/4)*4]
    movq    %r15, %rax
    shrq    $2, %rax
    salq    $5, %rax
    leaq    (%r10, %rax), %r10   # r10 = &B[i][(n/4)*4]

    # j index within row: (n/4)*4
    # We need to process r8 scalar elements

.LL_scalar_loop:
    cmpq    $0, %r8
    jle     .LL_next_i

    # Load B[i][j]
    vmovsd  %xmm4, (%r10)
    vpxor   %xmm1, %xmm1

    # k from i+1 to m-1
    movq    %rbx, %rax
    addq    $1, %rax
    cmpq    %r12, %rax
    jge     .LL_scalar_scale

    # ptr_A = A + ((i+1)*m + i)*8
    movq    %rbx, %rax
    addq    $1, %rax
    imulq   %r12, %rax
    addq    %rbx, %rax
    salq    $3, %rax
    leaq    (%r13, %rax), %rdx   # ptr_A

    # ptr_B = B + (i+1)*n + j, *8
    # j = (n/4)*4 + scalar_offset, where scalar_offset = 0 for first remainder element
    # We have r10 = &B[i][j]
    # ptr_B = r10 + n*8
    movq    %r15, %rax
    salq    $3, %rax
    leaq    (%r10, %rax), %r10   # r10 = &B[i+1][j]

    # k counter
    movq    %rbx, %r11
    addq    $1, %r11

.LL_skloop:
    cmpq    %r12, %r11
    jge     .LL_skdone

    # Load A[k][i]
    vmovsd  %xmm2, (%rdx)
    # Load B[k][j]
    vmovsd  %xmm3, (%r10)
    # Multiply and accumulate
    vmulsd  %xmm2, %xmm3, %xmm3
    vaddsd  %xmm1, %xmm3, %xmm1

    # Advance A by m8
    movq    %r12, %rax
    salq    $3, %rax
    leaq    (%rdx, %rax), %rdx

    # Advance B by n8
    movq    %r15, %rax
    salq    $3, %rax
    leaq    (%r10, %rax), %r10

    addq    $1, %r11
    jmp     .LL_skloop

.LL_skdone:
    # Add original B[i][j]
    vaddsd  %xmm4, %xmm1, %xmm1

.LL_scalar_scale:
    # Scale by alpha
    vmulsd  %xmm0, %xmm1, %xmm1

    # Store back
    vmovsd  %xmm1, (%r10)

    # Next scalar element
    addq    $8, %r10
    decq    %r8
    jmp     .LL_scalar_loop

.LL_next_i:
    addq    $1, %rbx
    jmp     .LL_outer

.LL_exit:
    vzeroupper
    addq    $16, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size trmm, .-trmm
