.globl jacobi1d
.text
.p2align 4,,15

jacobi1d:
    pushq   %rbp
    movq    %rsp, %rbp
    
    # SIMD constants (broadcast /3.0)
    vbroadcastsd .LC0(%rip), %ymm3
    
    # Load boundary values
    vmovsd  (%rdx), %xmm0           # xmm0 = A[0]
    vmovsd  (%rcx), %xmm2           # xmm2 = B[0]
    
    # Calculate loop bounds
    movq    %rsi, %r8               # r8 = n
    subq    $1, %r8                 # r8 = n-1
    lea     1(%rsi), %r9            # r9 = n+1
    lea     (%rdx,%r9,8), %r10      # r10 = &A[n+1]
    lea     (%rcx,%r9,8), %r11      # r11 = &B[n+1]
    
    # --- Time step loop ---
.LTsteps:
    decq    %rdi                    # tsteps--
    js      .LDone
    
    # --- Phase 1: Update B from A ---
    movq    %rdx, %r8               # r8 = &A[0]
    movq    %rcx, %r9               # r9 = &B[1]
    movq    %rsi, %r10
    subq    $2, %r10                # r10 = n-2 (loop count for elements 1 to n-2)
    shrq    $2, %r10
    jz      .LPhase1Scalar
    
.LPhase1Vec:
    vmovupd 8(%r8), %ymm0           # A[i], A[i+1], A[i+2], A[i+3]
    vmovupd 16(%r8), %ymm1          # A[i+1], A[i+2], A[i+3], A[i+4]
    
    # manual adjacent add
    vpermilpd $0x0, %ymm0, %ymm2
    vpermilpd $0x3, %ymm0, %ymm3
    vaddpd   %ymm2, %ymm3, %ymm2    # sums for pairs 0,1,2,3
    
    vpermilpd $0x0, %ymm1, %ymm4
    vpermilpd $0x3, %ymm1, %ymm5
    vaddpd   %ymm4, %ymm5, %ymm4    # sums for pairs 1,2,3,4
    
    # extract, add, divide
    vextractf128 $1, %ymm2, %xmm3
    vextractf128 $0, %ymm2, %xmm2
    vaddsd   %xmm2, %xmm3, %xmm2    # sum for i+2
    vaddsd   %xmm2, %xmm1, %xmm2    # total sum for i+2
    vmulsd   .LC0(%rip), %xmm2, %xmm2
    vmovsd   %xmm2, 8(%r9)          # B[i+2]
    
    vextractf128 $1, %ymm4, %xmm3
    vextractf128 $0, %ymm4, %xmm4
    vaddsd   %xmm4, %xmm3, %xmm4    # sum for i+3
    vaddsd   %xmm4, %xmm1, %xmm4    # total sum for i+3
    vmulsd   .LC0(%rip), %xmm4, %xmm4
    vmovsd   %xmm4, 16(%r9)         # B[i+3]
    
    # next
    addq    $4, %r8
    addq    $4, %r9
    decq    %r10
    jnz     .LPhase1Vec
    
.LPhase1Scalar:
    orq     %r10, %r10
    jz      .LPhase1Done
    
.LPhase1Loop:
    vmovsd  (%r8), %xmm0
    vmovsd  8(%r8), %xmm1
    vmovsd  16(%r8), %xmm2
    vaddsd  %xmm0, %xmm1, %xmm0
    vaddsd  %xmm0, %xmm2, %xmm0
    vmulsd  .LC0(%rip), %xmm0, %xmm0
    vmovsd  %xmm0, (%r9)
    addq    $8, %r8
    addq    $8, %r9
    decq    %r10
    jnz     .LPhase1Loop
    
.LPhase1Done:
    # --- Phase 2: Update A from B ---
    movq    %rcx, %r8               # r8 = &B[0]
    movq    %rdx, %r9               # r9 = &A[1]
    movq    %rsi, %r10
    subq    $2, %r10                # r10 = n-2
    shrq    $2, %r10
    jz      .LPhase2Scalar
    
.LPhase2Vec:
    vmovupd 8(%r8), %ymm0
    vmovupd 16(%r8), %ymm1
    
    vpermilpd $0x0, %ymm0, %ymm2
    vpermilpd $0x3, %ymm0, %ymm3
    vaddpd   %ymm2, %ymm3, %ymm2
    
    vpermilpd $0x0, %ymm1, %ymm4
    vpermilpd $0x3, %ymm1, %ymm5
    vaddpd   %ymm4, %ymm5, %ymm4
    
    vextractf128 $1, %ymm2, %xmm3
    vextractf128 $0, %ymm2, %xmm2
    vaddsd   %xmm2, %xmm3, %xmm2
    vaddsd   %xmm2, %xmm1, %xmm2
    vmulsd   .LC0(%rip), %xmm2, %xmm2
    vmovsd   %xmm2, 8(%r9)
    
    vextractf128 $1, %ymm4, %xmm3
    vextractf128 $0, %ymm4, %xmm4
    vaddsd   %xmm4, %xmm3, %xmm4
    vaddsd   %xmm4, %xmm1, %xmm4
    vmulsd   .LC0(%rip), %xmm4, %xmm4
    vmovsd   %xmm4, 16(%r9)
    
    addq    $4, %r8
    addq    $4, %r9
    decq    %r10
    jnz     .LPhase2Vec
    
.LPhase2Scalar:
    orq     %r10, %r10
    jz      .LPhase2Done
    
.LPhase2Loop:
    vmovsd  (%r8), %xmm0
    vmovsd  8(%r8), %xmm1
    vmovsd  16(%r8), %xmm2
    vaddsd  %xmm0, %xmm1, %xmm0
    vaddsd  %xmm0, %xmm2, %xmm0
    vmulsd  .LC0(%rip), %xmm0, %xmm0
    vmovsd  %xmm0, (%r9)
    addq    $8, %r8
    addq    $8, %r9
    decq    %r10
    jnz     .LPhase2Loop
    
.LPhase2Done:
    jmp     .LTsteps
    
.LDone:
    vzeroupper
    popq    %rbp
    ret

.section .rodata
.align 8
.LC0:
    .double 0.333333333333333333333
