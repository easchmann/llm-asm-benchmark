.text
.globl heat3d
.type heat3d, @function

.section .rodata
.align 8
.LC0:
    .double 0.125
.LC1:
    .double 6.0

.text

heat3d:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r8
    pushq   %r9
    pushq   %r10
    pushq   %r11

    # Save arguments
    movq    %rdi, %r12    # tsteps
    movq    %rsi, %r13    # n
    movq    %rdx, %r14    # A
    movq    %rcx, %r15    # B

    # Load constants
    vmovsd  .LC0, %xmm14   # 0.125
    vmovsd  .LC1, %xmm15   # 6.0

    # Compute strides: stride_i = n*n*8, stride_j = n*8
    movq    %r13, %r8
    imulq   %r13, %r8
    imulq   $8, %r8        # r8 = n*n*8
    movq    %r13, %r9
    imulq   $8, %r9        # r9 = n*8

    # n_minus_2 = n - 2, store in r10
    movq    %r13, %r10
    subq    $2, %r10

    # Time step loop
    testq   %r12, %r12
    jle     .Ldone

.Ltstep:
    # Forward: src=A(r14), dst=B(r15)
    movq    %r14, %rax     # rax = src
    movq    %r15, %rdx     # rdx = dst
    call    .Lhalf_step

    # Backward: src=B(r15), dst=A(r14)
    movq    %r15, %rax     # rax = src
    movq    %r14, %rdx     # rdx = dst
    call    .Lhalf_step

    decq    %r12
    testq   %r12, %r12
    jg      .Ltstep

.Ldone:
    popq    %r11
    popq    %r10
    popq    %r9
    popq    %r8
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .align 4
.Lhalf_step:
    # Entry: rax = src base, rdx = dst base
    # Available: r13=n, r8=stride_i(n*n*8), r9=stride_j(n*8), r10=n-2
    # We can clobber caller-saved registers: rax, rdx, rcx, rsi, rdi, r8-r11
    # But r8, r9, r10, r13 are needed and are callee-saved? No, they're in caller-saved range.
    # Actually r8-r11 are caller-saved. r13 is callee-saved (we preserved it in the caller).
    # Let's be careful. We'll use r14 and r15 for i and j loops since they are callee-saved and preserved by the caller's prologue.
    # But wait, we are in a sub-function that is called. We should not clobber callee-saved registers unless we save/restore them.
    # Since we are using a local label, we can treat this as inline code for simplicity, but we must preserve r12-r15, rbx, rbp.
    # The caller has already saved them. So we can use r14 and r15 safely if we preserve them? No, the caller saved them, so we can clobber them as long as we don't need the original values. But we do need the original values after the call returns? No, the caller restores them from the stack. So we are safe to clobber r14 and r15.
    
    movq    %rax, %r11     # r11 = src
    movq    %rdx, %rbx     # rbx = dst
    
    # i loop: i from 1 to n-2 (r10)
    movq    $1, %r14       # r14 = i
    
.Li_loop:
    cmpq    %r10, %r14
    jg      .Lhalf_done
    
    # offset_i = i * stride_i
    movq    %r14, %rsi
    imulq   %r8, %rsi      # rsi = i * stride_i
    
    # j loop: j from 1 to n-2
    movq    $1, %r15       # r15 = j
    
.Lj_loop:
    cmpq    %r10, %r15
    jg      .Lj_done
    
    # offset_ij = offset_i + j * stride_j
    movq    %r15, %rax
    imulq   %r9, %rax      # rax = j * stride_j
    addq    %rsi, %rax     # rax = offset_ij
    
    # Base pointers for this (i, j) row
    leaq    (%r11, %rax), %rdi   # rdi = &src[i][j][0]
    leaq    (%rbx, %rax), %rcx   # rcx = &dst[i][j][0]
    
    # k loop: k from 1 to n-2
    movq    $1, %rax       # rax = k
    
.Lk_loop:
    cmpq    %r10, %rax
    jg      .Lk_done
    
    # addr = &src[i][j][k] = rdi + k*8
    leaq    (%rdi, %rax, 8), %r11  # r11 = &src[i][j][k]
    
    # Load center and 6 neighbors
    vmovsd  (%r11), %xmm0        # xmm0 = A[i][j][k]
    vmovsd  -8(%r11), %xmm1     # xmm1 = A[i][j][k-1]
    vmovsd  8(%r11), %xmm2      # xmm2 = A[i][j][k+1]
    
    # i neighbors: offset ± stride_i
    # Since stride_i can be large, we compute the addresses separately
    leaq    (%r11, -%r8), %r12   # r12 = &src[i-1][j][k]
    vmovsd  (%r12), %xmm3           # xmm3 = A[i-1][j][k]
    
    leaq    (%r11, %r8), %r12      # r12 = &src[i+1][j][k]
    vmovsd  (%r12), %xmm4           # xmm4 = A[i+1][j][k]
    
    # j neighbors: offset ± stride_j
    leaq    (%r11, -%r9), %r12   # r12 = &src[i][j-1][k]
    vmovsd  (%r12), %xmm5           # xmm5 = A[i][j-1][k]
    
    leaq    (%r11, %r9), %r12      # r12 = &src[i][j+1][k]
    vmovsd  (%r12), %xmm6           # xmm6 = A[i][j+1][k]
    
    # Compute laplacian = (i_prev + i_next) + (j_prev + j_next) + (k_prev + k_next) - 6*center
    vaddsd  %xmm3, %xmm4, %xmm7    # xmm7 = i_prev + i_next
    vaddsd  %xmm5, %xmm6, %xmm8    # xmm8 = j_prev + j_next
    vaddsd  %xmm1, %xmm2, %xmm9    # xmm9 = k_prev + k_next
    vaddsd  %xmm7, %xmm8, %xmm10   # xmm10 = (i_prev+i_next) + (j_prev+j_next)
    vaddsd  %xmm10, %xmm9, %xmm11  # xmm11 = sum of all 6 neighbors
    vmulsd  %xmm15, %xmm0, %xmm12  # xmm12 = 6.0 * center
    vsubsd  %xmm12, %xmm11, %xmm13 # xmm13 = laplacian
    vmulsd  %xmm14, %xmm13, %xmm13 # xmm13 = 0.125 * laplacian
    vaddsd  %xmm0, %xmm13, %xmm0   # xmm0 = center + 0.125*laplacian
    
    # Store to dst[i][j][k] = rcx + k*8
    leaq    (%rcx, %rax, 8), %r12
    vmovsd  %xmm0, (%r12)
    
    incq    %rax
    jmp     .Lk_loop
    
.Lk_done:
    incq    %r15
    jmp     .Lj_loop
    
.Lj_done:
    incq    %r14
    jmp     .Li_loop
    
.Lhalf_done:
    ret
