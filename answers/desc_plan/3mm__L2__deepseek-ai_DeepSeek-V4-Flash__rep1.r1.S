    .text
    .globl mm3

mm3:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    
    # Save original arguments in callee-saved registers
    movq    %rdi, %rbx          # ni
    movq    %rsi, %r12          # nj
    movq    %rdx, %r13          # nk
    movq    %rcx, %r14          # nl
    movq    %r8,  %r15          # nm
    
    # Load pointer arguments from stack
    movq     8(%rsp), %r10      # A
    movq     16(%rsp), %r11     # B
    movq     24(%rsp), %r8      # F
    movq     32(%rsp), %r9      # C
    movq     40(%rsp), %rax     # D
    movq     48(%rsp), %rcx     # G
    
    # Save E pointer (originally in r9) - use stack
    pushq   %r9                 # Save E pointer on stack
    
    # ------------------------------------------------------------------
    # Phase 1: E = A*B
    # rbx=ni, r12=nj, r13=nk
    # E pointer at (%rsp)
    # A=r10, B=r11
    # ------------------------------------------------------------------
    
    xorl    %eax, %eax          # i = 0
.L1_i:
    cmpq    %rbx, %rax
    jge     .L1_i_end
    
    xorl    %edx, %edx          # j = 0
.L1_j:
    cmpq    %r12, %rdx
    jge     .L1_j_end
    
    # E(i,j) address: E + (i*nj + j)*8
    movq    %r12, %rsi
    imulq   %rax, %rsi
    addq    %rdx, %rsi
    movq    (%rsp), %rdi        # E pointer
    leaq    (%rdi,%rsi,8), %rsi # &E[i][j]
    
    vxorpd  %ymm0, %ymm0, %ymm0 # accumulator
    
    # Arow = A + i*nk
    movq    %r13, %rsi
    imulq   %rax, %rsi
    leaq    (%r10,%rsi,8), %rsi # &A[i][0]
    
    # Bcol = B + j
    leaq    (%r11,%rdx,8), %rdi # &B[0][j]
    
    xorl    %ecx, %ecx          # k = 0
.L1_k:
    cmpq    %r13, %rcx
    jge     .L1_k_end
    
    movq    %r13, %r8
    subq    %rcx, %r8
    cmpq    $4, %r8
    jl      .L1_k_scalar
    
    vmovupd (%rsi), %ymm1
    vmovupd (%rdi), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    
    addq    $32, %rsi
    movq    %r12, %r8
    shlq    $5, %r8             # nj*32
    addq    %r8, %rdi
    addq    $4, %rcx
    jmp     .L1_k
    
.L1_k_scalar:
    movsd   (%rsi), %xmm1
    movsd   (%rdi), %xmm2
    mulsd   %xmm2, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    
    addq    $8, %rsi
    movq    %r12, %r8
    shlq    $3, %r8              # nj*8
    addq    %r8, %rdi
    incq    %rcx
    cmpq    %r13, %rcx
    jl      .L1_k_scalar
    
.L1_k_end:
    vmovsd  %xmm0, (%rsi)   # store scalar result
    
    incq    %rdx
    jmp     .L1_j
.L1_j_end:
    incq    %rax
    jmp     .L1_i
.L1_i_end:
    
    # ------------------------------------------------------------------
    # Phase 2: F = C*D
    # r12=nj, r14=nl, r15=nm
    # C=r9, D=rax, F=r8
    # ------------------------------------------------------------------
    
    # Save pointers we'll need later
    pushq   %r8                 # Save F
    pushq   %r9                 # Save C
    pushq   %rax                # Save D
    
    # Loop: i = 0 to nj-1, j = 0 to nl-1
    xorl    %eax, %eax          # i = 0
.L2_i:
    cmpq    %r12, %rax
    jge     .L2_i_end
    
    xorl    %ecx, %ecx          # j = 0
.L2_j:
    cmpq    %r14, %rcx
    jge     .L2_j_end
    
    # Get pointers from stack
    movq    16(%rsp), %rdi      # C
    movq    24(%rsp), %rsi      # D
    movq    8(%rsp), %r8        # F
    
    # F(i,j) address: i*nl + j
    movq    %r14, %r9
    imulq   %rax, %r9
    addq    %rcx, %r9
    leaq    (%r8,%r9,8), %r8    # &F[i][j]
    
    vxorpd  %ymm0, %ymm0, %ymm0
    
    # Crow = C + i*nm
    movq    %r15, %r9
    imulq   %rax, %r9
    leaq    (%rdi,%r9,8), %rdi  # &C[i][0]
    
    # Dcol = D + j
    leaq    (%rsi,%rcx,8), %rsi # &D[0][j]
    
    xorl    %edx, %edx          # k = 0
.L2_k:
    cmpq    %r15, %rdx
    jge     .L2_k_end
    
    movq    %r15, %r9
    subq    %rdx, %r9
    cmpq    $4, %r9
    jl      .L2_k_scalar
    
    vmovupd (%rdi), %ymm1
    vmovupd (%rsi), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    
    addq    $32, %rdi
    movq    %r14, %r9
    shlq    $5, %r9             # nl*32
    addq    %r9, %rsi
    addq    $4, %rdx
    jmp     .L2_k
    
.L2_k_scalar:
    movsd   (%rdi), %xmm1
    movsd   (%rsi), %xmm2
    mulsd   %xmm2, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    
    addq    $8, %rdi
    movq    %r14, %r9
    shlq    $3, %r9              # nl*8
    addq    %r9, %rsi
    incq    %rdx
    cmpq    %r15, %rdx
    jl      .L2_k_scalar
    
.L2_k_end:
    vmovsd  %xmm0, (%r8)       # store scalar result
    
    incq    %rcx
    jmp     .L2_j
.L2_j_end:
    incq    %rax
    jmp     .L2_i
.L2_i_end:
    
    # Clean up saved pointers from phase 2
    addq    $24, %rsp
    
    # ------------------------------------------------------------------
    # Phase 3: G = E*F
    # rbx=ni, r12=nj, r14=nl
    # E pointer at (%rsp) (saved earlier)
    # G pointer in rcx (from argument list)
    # F pointer need to reload from stack
    # ------------------------------------------------------------------
    
    movq    24(%rsp), %r8       # F pointer from original stack
    movq    48(%rsp), %rcx      # G pointer from original stack
    
    xorl    %eax, %eax          # i = 0
.L3_i:
    cmpq    %rbx, %rax
    jge     .L3_i_end
    
    xorl    %ecx, %ecx          # j = 0
.L3_j:
    cmpq    %r14, %rcx
    jge     .L3_j_end
    
    # G(i,j) address: i*nl + j
    movq    %r14, %r9
    imulq   %rax, %r9
    addq    %rcx, %r9
    leaq    (%r8,%r9,8), %r9    # &G[i][j]  (but r8 is F, not G)
    
    # Fix: G(i,j) = G + (i*nl + j)*8
    movq    48(%rsp), %r10      # G pointer
    movq    %r14, %r11
    imulq   %rax, %r11
    addq    %rcx, %r11
    leaq    (%r10,%r11,8), %r9  # &G[i][j]
    
    # E row i
    movq    %r12, %rsi
    imulq   %rax, %rsi
    movq    (%rsp), %rdi        # E
    leaq    (%rdi,%rsi,8), %rsi # &E[i][0]
    
    # F column j
    movq    24(%rsp), %rdi      # F
    leaq    (%rdi,%rcx,8), %rdi # &F[0][j]
    
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %edx, %edx          # k = 0
.L3_k:
    cmpq    %r12, %rdx
    jge     .L3_k_end
    
    movq    %r12, %r10
    subq    %rdx, %r10
    cmpq    $4, %r10
    jl      .L3_k_scalar
    
    vmovupd (%rsi), %ymm1
    vmovupd (%rdi), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    
    addq    $32, %rsi
    movq    %r14, %r10
    shlq    $5, %r10             # nl*32
    addq    %r10, %rdi
    addq    $4, %rdx
    jmp     .L3_k
    
.L3_k_scalar:
    movsd   (%rsi), %xmm1
    movsd   (%rdi), %xmm2
    mulsd   %xmm2, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    
    addq    $8, %rsi
    movq    %r14, %r10
    shlq    $3, %r10              # nl*8
    addq    %r10, %rdi
    incq    %rdx
    cmpq    %r12, %rdx
    jl      .L3_k_scalar
    
.L3_k_end:
    vmovsd  %xmm0, (%r9)       # store scalar result to G[i][j]
    
    incq    %rcx
    jmp     .L3_j
.L3_j_end:
    incq    %rax
    jmp     .L3_i
.L3_i_end:
    
    # Clean up: pop saved E pointer
    addq    $8, %rsp
    
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
