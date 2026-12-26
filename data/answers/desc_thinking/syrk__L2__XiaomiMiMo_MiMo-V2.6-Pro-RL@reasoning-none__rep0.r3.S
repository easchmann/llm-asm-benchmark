    .text
    .globl syrk
    .type syrk, @function
syrk:
    # Prologue
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbx

    # Arguments
    movq    %rdi, %r12        # r12 = n
    movq    %rsi, %r13        # r13 = m
    # rdx = C
    # rcx = A

    vmovsd  %xmm0, %xmm15     # Alpha in %xmm15
    vmovsd  %xmm1, %xmm14     # Beta in %xmm14

    vzeroupper

    movq    $0, %r14             # i = 0

.loop_i:
    cmpq    %r12, %r14
    jge     .done

    # Calculate A Row Addresses
    movq    %r14, %r8
    imulq   %r13, %r8
    leaq    (%rcx, %r8, 8), %rax  # rax = A + i*m*8

    # q = n - i
    movq    %r12, %r8
    subq    %r14, %r8             # r8 = n - i

    # RA = i*n + i
    movq    %r14, %r15
    imulq   %r12, %r15
    addq    %r14, %r15           # r15 = C offset (doubles)
    leaq    (%rdx, %r15, 8), %rbx # Save base C ptr in rbx

    # Scale C[i:i, i] = beta * C[i:i, i] (scalar)
    # Start with j = 0
    movq    $0, %r11             # j index offset
    
    # Scale diagonal C[i][i]
    vmovsd   (%rbx), %xmm2
    vmulsd   %xmm14, %xmm2, %xmm2
    vmovsd   %xmm2, (%rbx)

    # Scale remaining column elements
    movq    $1, %r15
.scale_loop:
    cmpq    %r15, %r8
    jle     .scale_done
    
    # Load C[i+r15][i]
    vmovsd   (%rbx, %r15, 8), %xmm2
    vmulsd   %xmm14, %xmm2, %xmm2
    vmovsd   %xmm2, (%rbx, %r15, 8)
    
    incq    %r15
    jmp     .scale_loop
.scale_done:

    # Compute Dot Product of A[i][k] * A[i][k] (Diagonal)
    vpxord   %xmm9, %xmm9, %xmm9
    movq    %r13, %r15
    movq    %rax, %r10           # Save row ptr
    
.diag_loop:
    testq   %r15, %r15
    jz      .diag_done
    
    vmovsd   (%rax), %xmm10
    vmulsd   %xmm10, %xmm10, %xmm10
    vaddsd   %xmm10, %xmm9, %xmm9
    
    addq    $8, %rax
    decq    %r15
    jmp     .diag_loop
.diag_done:
    movq    %r10, %rax           # Restore row ptr

    # Store Diagonal result
    // Calculate dot product * alpha + beta * C[i][i]
    vmulsd   %xmm15, %xmm9, %xmm9 # alpha * dot
    // We already scaled C[i][i] by beta earlier
    vaddsd   %xmm9, (%rbx), %xmm9 
    vmovsd   %xmm9, (%rbx)

    incq    %r14
    jmp     .loop_i

.done:
    popq    %rbx
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret

    .section .note.GNU-stack,"",@progbits
