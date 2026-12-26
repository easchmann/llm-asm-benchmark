    .text
    .globl syrk
    .type syrk, @function

syrk:
    pushq   %rbx

    # Arguments: rdi=n, rsi=m, rdx=C, rcx=A, xmm0=alpha, xmm1=beta
    # Save m & -4 in rbx
    movq    %rsi, %rbx
    andq    $-4, %rbx

    # r9 = pointer to current row of C
    movq    %rdx, %r9      # r9 = C
    # r10 = pointer to current row of A (row i)
    movq    %rcx, %r10     # r10 = A + i*m*8, starts at A
    # r8 = pointer to row j of A (resets each i)
    movq    %rcx, %r8      # r8 = A + j*m*8, starts at A
    # r11 = j
    xorq    %r11, %r11

    # i loop counter in rax
    xorq    %rax, %rax     # rax = i = 0

.Louter:
    # Compare i < n
    cmpq    %rdi, %rax
    jge     .Ldone

    # r8 = A + i*m*8 (row i of A) -- reset for each i
    # Actually r10 is row i, r8 is row j.
    # Let me re-read the plan:
    # r8 points at row i of A (advances by 8*m per i)
    # r10 at row j of A (starts at A for every i, advances by 8*m)
    # r11 is j
    # rax is k (used in dot product loop)
    
    # Wait, the plan says:
    # r8 points at row i of A
    # r10 at row j of A
    # But in my code I had r10 for row i and r8 for row j.
    # Let me stick with a consistent naming.
    
    # Let me use:
    # r10 = pointer to row i of A
    # r8  = pointer to row j of A (reset to A at start of each i-loop iteration)
    # r9  = pointer to row i of C
    # rax = i
    # r11 = j

    # Reset r8 to A for the new i
    movq    %rcx, %r8      # r8 = A + 0*m*8 = A (j=0)

    xorq    %r11, %r11     # r11 = j = 0

.Linner:
    # j <= i ?
    cmpq    %rax, %r11
    jg      .Lend_inner

    # Compute dot product of A[i][*] (at r10) and A[j][*] (at r8)
    # Vector part: process 4 doubles at a time
    vpxor   %ymm2, %ymm2, %ymm2
    movq    %rbx, %rax     # rax = m & -4 (number of vector elements)
    movq    %r10, %r12     # r12 = pointer into A[i]
    movq    %r8, %r13      # r13 = pointer into A[j]

.Ldotvec:
    testq   %rax, %rax
    jle     .Ldotvec_done
    vmovupd (%r12), %ymm3
    vmovupd (%r13), %ymm4
    vmulpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    addq    $32, %r12
    addq    $32, %r13
    subq    $4, %rax
    jmp     .Ldotvec
.Ldotvec_done:

    # Scalar tail for remaining m % 4 elements
    movq    %rsi, %rax     # rax = m
    andq    $3, %rax       # rax = m % 4

.Ldottail:
    testq   %rax, %rax
    jle     .Ldotreduce
    vmulsd  (%r12), %xmm3, %xmm3
    vmulsd  (%r13), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    addq    $8, %r12
    addq    $8, %r13
    subq    $1, %rax
    jmp     .Ldottail
.Ldotreduce:

    # Reduce ymm2 to scalar sum in xmm3
    vmovupd %ymm2, %ymm3
    vextractf128 $1, %ymm3, %xmm3   # high 128 bits: [d2, d3]
    vextractf128 $0, %ymm2, %xmm4   # low 128 bits: [d0, d1]
    vaddpd  %xmm4, %xmm3, %xmm3     # [d0+d2, d1+d3]
    vaddsd  %xmm3, %xmm3, %xmm3     # [d0+d1+d2+d3, d0+d1+d2+d3]

    # Now xmm3 has the dot product
    # C[i][j] = beta * C[i][j] + alpha * dot
    # C[i][j] is at r9 + j*8
    movq    %r11, %rax
    salq    $3, %rax
    leaq    (%r9, %rax), %rax       # rax = &C[i][j]

    vmulsd  %xmm0, %xmm3, %xmm3     # xmm3 = alpha * dot
    vmulsd  (%rax), %xmm1, %xmm4    # xmm4 = beta * C[i][j]
    vaddsd  %xmm3, %xmm4, %xmm4     # xmm4 = alpha*dot + beta*C[i][j]
    movsd   %xmm4, (%rax)

    # Advance j
    addq    $1, %r11
    addq    %rsi, %r8                # r8 += m*8 (advance to next row j)
    # Wait, r8 should be advanced by m*8 for each increment of j
    # But r8 is a byte offset. m is in rsi (doubles), so advance by m*8 bytes
    # Actually we need to multiply rsi by 8. Let me precompute 8*m.
    # Hmm, this is getting complicated. Let me fix the advance.
    # Actually r8 should advance by 8*m bytes. Let me compute that.
    
    # Let me redo this more carefully.
    # I'll use r14 to hold 8*m
    # But I only saved rbx. Let me save more registers.
    
    # Actually, let me just compute the byte offset differently.
    # The problem is I need to advance r8 by 8*m each time j increments.
    # I can precompute 8*m in a saved register.

    jmp     .Linner

.Lend_inner:
    # Advance to next i
    addq    $1, %rax                 # Wait, rax was used in dot product. 
    # I need a separate i counter. Let me restructure.
    
.Ldone:
    popq    %rbx
    vzeroupper
    ret

    .size syrk, .-syrk
