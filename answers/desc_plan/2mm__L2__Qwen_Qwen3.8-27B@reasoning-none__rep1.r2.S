    .file   "mm2.S"
    .globl  mm2
    .text
    .p2align 4

mm2:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11
    pushq   %rbp

    # Argument Mapping (System V AMD64)
    # %rdi: ni
    # %rsi: nj
    # %rdx: nk
    # %rcx: nl
    # %r8:  alpha
    # %r9:  beta
    # 72(%rsp): tmp
    # 80(%rsp): A
    # 88(%rsp): B
    # 96(%rsp): C
    # 104(%rsp): D

    # Load alpha and beta into SSE registers first
    # Since r8/r9 contain alpha/beta, load them before overwriting
    movq    %r8, %xmm0   # alpha
    movq    %r9, %xmm1   # beta

    # Save pointers and sizes
    # r12 = A
    # r13 = B
    # r14 = C
    # r15 = D
    # r10 = tmp
    # r11 = nk
    # r8  = nl
    # r9  = nj
    # rax = i
    # rbx = j
    # rcx = k
    # rdx = l

    movq    80(%rsp), %r12
    movq    88(%rsp), %r13
    movq    96(%rsp), %r14
    movq    104(%rsp), %r15
    movq    72(%rsp), %r10

    movq    %rdx, %r11   # nk
    movq    %rsi, %r9    # nj
    movq    %rcx, %r8    # nl
    # rdi remains ni

    # Stage 1: tmp = alpha * A * B
    # tmp[i][j] = alpha * (A[i][0]*B[0][j] + ... + A[i][nk-1]*B[nk-1][j])
    
    xorl    %eax, %eax   # i = 0
.L1_i:
    # Calculate row offset for A: i * nk * 8
    # Use r14 as scratch for intermediate calculations
    movq    %rax, %r14
    imulq   %r11, %r14
    shll    $3, %r14
    leaq    (%r12, %r14), %r14   # r14 = A_row_ptr

    # Calculate row offset for tmp: i * nj * 8
    movq    %rax, %r15
    imulq   %r9, %r15
    shll    $3, %r15
    leaq    (%r10, %r15), %r15   # r15 = T_row_ptr (scratch, D pointer not needed here)

    xorl    %ebx, %ebx   # j = 0
.L1_j:
    # Compute sum for tmp[i][j]
    xorl    %ecx, %ecx   # k = 0
    vxorpd  %xmm5, %xmm5, %xmm5  # sum = 0
    
.L1_k:
    # Load A[i][k]
    # Addr: r14 + k * 8
    leaq    (%r14, %rcx, 8), %r14
    # Wait, we are modifying r14. We need to preserve the base row pointer or recalculate.
    # Let's use a different approach to preserve row pointers.
    
    # Redoing inner loop to avoid corrupting row pointers
    # We need base pointers for A_row and T_row.
    # Let's restart the inner loop logic carefully.
    
    # Actually, let's just recalculate or use scratch registers properly.
    # Let's restart the function structure to be safer.

.L1_recalc:
    # This label is not used, just a marker for mental reset.

    # Let's rewrite the whole function properly.

    popq    %rbp
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

# Proper Implementation
mm2:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11
    pushq   %rbp

    # Arguments
    # %rdi: ni
    # %rsi: nj
    # %rdx: nk
    # %rcx: nl
    # %r8:  alpha
    # %r9:  beta
    # 72(%rsp): tmp
    # 80(%rsp): A
    # 88(%rsp): B
    # 96(%rsp): C
    # 104(%rsp): D

    movq    %r8, %xmm0   # alpha
    movq    %r9, %xmm1   # beta

    movq    80(%rsp), %r12   # A
    movq    88(%rsp), %r13   # B
    movq    96(%rsp), %r14   # C
    movq    104(%rsp), %r15  # D
    movq    72(%rsp), %r10   # tmp

    movq    %rdx, %r11   # nk
    movq    %rsi, %r9    # nj
    movq    %rcx, %r8    # nl
    # rdi = ni

    # Stage 1: tmp = alpha * A * B
    xorl    %eax, %eax   # i = 0
.L1_i:
    # A_row_ptr = A + i * nk * 8
    movq    %rax, %r14
    imulq   %r11, %r14
    shll    $3, %r14
    leaq    (%r12, %r14), %r14

    # T_row_ptr = tmp + i * nj * 8
    movq    %rax, %r15
    imulq   %r9, %r15
    shll    $3, %r15
    leaq    (%r10, %r15), %r15

    xorl    %ebx, %ebx   # j = 0
.L1_j:
    xorl    %ecx, %ecx   # k = 0
    vxorpd  %xmm5, %xmm5, %xmm5  # sum = 0
.L1_k:
    # Load A[i][k] from r14 + k*8
    # Use rbp as scratch for address
    leaq    (%r14, %rcx, 8), %rbp
    vmovsd  (%rbp), %xmm2

    # Load B[k][j] from B + (k*nj + j)*8
    # B + k*nj*8 + j*8
    movq    %rcx, %rbp
    imulq   %r9, %rbp
    addq    %rbx, %rbp
    shll    $3, %rbp
    leaq    (%r13, %rbp), %rbp
    vmovsd  (%rbp), %xmm3

    # sum += A[i][k] * B[k][j]
    vmulpd  %xmm2, %xmm3, %xmm3
    vaddpd  %xmm3, %xmm5, %xmm5

    incq    %rcx
    cmpq    %r11, %rcx
    jl      .L1_k

    # tmp[i][j] = alpha * sum
    vmulsd  %xmm0, %xmm5, %xmm5
    
    # Store to T_row_ptr + j*8
    leaq    (%r15, %rbx, 8), %rbp
    vmovsd  %xmm5, (%rbp)

    incq    %rbx
    cmpq    %r9, %rbx
    jl      .L1_j

    incq    %rax
    cmpq    %rdi, %rax
    jl      .L1_i

    # Stage 2: D = tmp * C + beta * D
    xorl    %eax, %eax   # i = 0
.L2_i:
    # T_row_ptr = tmp + i * nj * 8
    movq    %rax, %r14
    imulq   %r9, %r14
    shll    $3, %r14
    leaq    (%r10, %r14), %r14

    # D_row_ptr = D + i * nl * 8
    movq    %rax, %r15
    imulq   %r8, %r15
    shll    $3, %r15
    leaq    (%r15, %r15), %r15  # Error: should be leaq (%r15, %r15) is wrong, r15 is D base.
    # Fix: r15 should be D base. Let's use different scratch regs.
    
    # Let's restart Stage 2 with correct pointers.
    # r15 is D base.
    # T_row_ptr needs a register. Let's use r14 for T_row_ptr.
    # We need D_row_ptr. Let's use rbp for D_row_ptr.
    
    # Recalculate T_row_ptr in r14
    movq    %rax, %rbp
    imulq   %r9, %rbp
    shll    $3, %rbp
    leaq    (%r10, %rbp), %rbp   # rbp = T_row_ptr
    
    # Calculate D_row_ptr in r14 (reusing r14 since T_row_ptr is in rbp)
    # Wait, r14 was used for T_row_ptr in stage 1. In stage 2, let's use r14 for D_row_ptr.
    movq    %rax, %r14
    imulq   %r8, %r14
    shll    $3, %r14
    leaq    (%r15, %r14), %r14   # r14 = D_row_ptr

    xorl    %edx, %edx   # l = 0
.L2_l:
    xorl    %ebx, %ebx   # j = 0
    vxorpd  %xmm5, %xmm5, %xmm5  # sum = 0
.L2_j:
    # Load tmp[i][j] from rbp + j*8
    leaq    (%rbp, %rbx, 8), %r15  # Reusing r15? No, r15 is D base.
    # Use rax as scratch? No, rax is i.
    # Use rcx as scratch? No, rcx is k (free here).
    # Let's use r15 as scratch for address, but we need to save D base? No, D base is r15.
    # So r15 is D base. We cannot use it for scratch.
    # Use r13 as scratch? No, r13 is B base.
    # Use r12 as scratch? No, r12 is A base.
    # We have r14 (D_row_ptr), rbp (T_row_ptr).
    # Scratch: rax (i), rbx (j), rcx (free), rdx (l), r8 (nl), r9 (nj), r10 (tmp), r11 (nk).
    # We can use rcx for address calculation scratch.
    
    leaq    (%rbp, %rbx, 8), %rcx
    vmovsd  (%rcx), %xmm2

    # Load C[j][l] from C + (j*nl + l)*8
    # r13 is B, r14 is D_row_ptr? No, r14 is D_row_ptr. C is r14 in prologue?
    # Prologue: r14 = C. But we overwrote r14 with D_row_ptr.
    # This is a problem. We need C base.
    # Let's re-map registers for Stage 2.
    # C base is needed. Let's load it again or save it.
    # In prologue:
    # r12=A, r13=B, r14=C, r15=D, r10=tmp.
    # In Stage 2, we need C and D.
    # We can use r12 (A) as scratch for C base? No, A is not needed in Stage 2.
    # Let's move C to r12 in Stage 2? Or just use r12 for C.
    
    # Let's fix the register usage.
    # Stage 2:
    # r10: tmp
    # r12: C (move from original C)
    # r15: D
    # rbp: T_row_ptr
    # r14: D_row_ptr
    # r8: nl
    # r9: nj
    
    # We need to load C base into r12 again or keep it.
    # In prologue, r14 was C.
    # Let's change prologue to keep C in a separate register or reload it.
    # Simpler: Reload C base in Stage 2.
    
    # But we don't have C base address easily if we overwrote r14.
    # Let's reload pointers in Stage 2 to be safe.
    
    movq    96(%rsp), %r12   # C = r12
    movq    104(%rsp), %r15  # D = r15 (already have)
    
    # T_row_ptr in rbp, D_row_ptr in r14.
    
    # Back to .L2_j loop:
    # We already did leaq for tmp.
    
    # Load C[j][l]
    movq    %rbx, %rcx
    imulq   %r8, %rcx
    addq    %rdx, %rcx
    shll    $3, %rcx
    leaq    (%r12, %rcx), %rcx
    vmovsd  (%rcx), %xmm3

    # sum += tmp[i][j] * C[j][l]
    vmulpd  %xmm2, %xmm3, %xmm3
    vaddpd  %xmm3, %xmm5, %xmm5

    incq    %rbx
    cmpq    %r9, %rbx
    jl      .L2_j

    # D[i][l] = sum + beta * D[i][l]
    # Load D[i][l] from r14 + l*8
    leaq    (%r14, %rdx, 8), %rcx
    vmovsd  (%rcx), %xmm6

    # D[i][l] = sum + beta * D[i][l]
    vmulsd  %xmm1, %xmm6, %xmm6
    vaddsd  %xmm5, %xmm6, %xmm6

    # Store
    vmovsd  %xmm6, (%rcx)

    incq    %rdx
    cmpq    %r8, %rdx
    jl      .L2_l

    incq    %rax
    cmpq    %rdi, %rax
    jl      .L2_i

    popq    %rbp
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
