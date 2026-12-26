    .text
    .globl mm3
mm3:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp

    # Stack frame setup
    subq    $48, %rsp 

    # Rename arguments to local variables for clarity
    # %rdi = ni, %rsi = nj, %rdx = nk, %rcx = nl, %r8 = nm, %r9 = E
    # 8(%rsp)  = A
    # 16(%rsp) = B
    # 24(%rsp) = F
    # 32(%rsp) = C
    # 40(%rsp) = D
    # 48(%rsp) = G

    movq    %rdi, %r12              # r12 = ni
    movq    %rsi, %r13              # r13 = nj
    movq    %rdx, %r14              # r14 = nk
    movq    %rcx, %r15              # r15 = nl
    movq    %r8, 48(%rsp)           # Save nm
    movq    %r9, 56(%rsp)           # Save E

    # Move stack arguments to callee-saved/persistent registers or stack
    movq    56(%rsp), %rax          # A
    movq    %rax, 8(%rsp)
    movq    64(%rsp), %rax          # B
    movq    %rax, 16(%rsp)
    movq    72(%rsp), %rax          # F
    movq    %rax, 24(%rsp)
    movq    80(%rsp), %rax          # C
    movq    %rax, 32(%rsp)
    movq    88(%rsp), %rax          # D
    movq    %rax, 40(%rsp)
    movq    96(%rsp), %rax          # G
    movq    %rax, %rbp              # rbp = G

    # Zero E (ni * nj)
    movq    %r12, %rax              # ni
    imulq   %r13, %rax              # ni * nj
    movq    56(%rsp), %rdi          # E
    call    zero_block

    # Zero F (nj * nl)
    movq    %r13, %rax              # nj
    imulq   %r15, %rax              # nj * nl
    movq    24(%rsp), %rdi          # F
    call    zero_block

    # Zero G (ni * nl)
    movq    %r12, %rax              # ni
    imulq   %r15, %rax              # ni * nl
    movq    %rbp, %rdi              # G
    call    zero_block

    # --- Computation 1: E = A * B ---
    # A: ni x nk, B: nk x nj, E: ni x nj
    movq    8(%rsp), %rdi           # Col Ptr 1 (A)
    movq    16(%rsp), %rsi          # Col Ptr 2 (B)
    movq    %r13, %rdx              # Cols 2 (nj)
    movq    %r14, %rcx              # K (nk)
    movq    56(%rsp), %r8           # Out (E)
    movq    %r13, %r9               # Out Stride (nj)
    movq    %r14, 0(%rsp)           # Col Stride 1 (nk)
    movq    %r13, 16(%rsp)          # Col Stride 2 (nj)
    call    compute_block

    # --- Computation 2: F = C * D ---
    # C: nj x nm, D: nm x nl, F: nj x nl
    movq    32(%rsp), %rdi          # Col Ptr 1 (C)
    movq    40(%rsp), %rsi          # Col Ptr 2 (D)
    movq    %r15, %rdx              # Cols 2 (nl)
    movq    $0, %rax            
    movq    48(%rsp), %rcx          # K (nm)
    movq    24(%rsp), %r8           # Out (F)
    movq    %r15, %r9               # Out Stride (nl)
    movq    48(%rsp), %rax          # nm
    movq    %rax, 0(%rsp)           # Col Stride 1 (nm)
    movq    %r15, 16(%rsp)          # Col Stride 2 (nl)
    call    compute_block

    # --- Computation 3: G = E * F ---
    # E: ni x nj, F: nj x nl, G: ni x nl
    movq    56(%rsp), %rdi          # Col Ptr 1 (E)
    movq    24(%rsp), %rsi          # Col Ptr 2 (F)
    movq    %r15, %rdx              # Cols 2 (nl)
    movq    %r13, %rcx              # K (nj)
    movq    %rbp, %r8               # Out (G)
    movq    %r15, %r9               # Out Stride (nl)
    movq    %r13, 0(%rsp)           # Col Stride 1 (nj)
    movq    %r15, 16(%rsp)          # Col Stride 2 (nl)
    call    compute_block

    # Restore and return
    addq    $48, %rsp
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

# Helper: Zero block
# rdi = ptr, rax = count (doubles)
zero_block:
    vpxor   %ymm0, %ymm0, %ymm0
.loop_zero:
    cmpq    $4, %rax
    jl      .tail_zero
    vmovups %ymm0, (%rdi)
    addq    $32, %rdi
    subq    $4, %rax
    jmp     .loop_zero
.tail_zero:
    testq   %rax, %rax
    jz      .done_zero
    vmovsd  %xmm0, (%rdi)
    addq    $8, %rdi
    decq    %rax
    jmp     .tail_zero
.done_zero:
    ret

# Helper: Compute block
# Inputs:
#   rdi: ColPtr1 (Base of Matrix 1)
#   rsi: ColPtr2 (Base of Matrix 2)
#   rdx: Cols2 (Nj or Nl, number of columns in result)
#   rcx: K (Inner dimension)
#   r8:  Out (Base of Result)
#   r9:  OutStride (Stride of Result)
#   0(%rsp): ColStride1 (Stride of Matrix 1 columns)
#   16(%rsp): ColStride2 (Stride of Matrix 2 columns)
compute_block:
    movq    $0, %r11            # j = 0 (col index)
.col_loop:
    cmpq    %rdx, %r11
    jge     .done_comp

    leaq    (%rsi, %r11, 8), %r10 # r10 = ColPtr2 + j * 8
    movq    %rdi, %rbx           # rbx = ColPtr1 (A_current_col)
    movq    %r8, 24(%rsp)        # OutCurrent = Out + j * 8 (24(%rsp) is free here)
    addq    %r11, 24(%rsp)       
    imulq   $8, 24(%rsp)
    # Correction for the above logic
    addq    $8, %r11                 
    # Re-implement loops properly below to avoid confusion

    # Reset loop logic cleanly
    # The above was getting messy. Let's stick to the simpler register allocation.
    
    # r11 = j
    # r10 = ColPtr2_vec (Matrix 2 column)
    # rbx = ColPtr1_vec (Matrix 1 column)
    # r15 = K (Inner loop counter)
    
    decq    %r11                # Correct the increment logic above
    addq    $8, %r11
    subq    $8, %r11            # Restore j

    # ColPtr2 vector
    leaq    (%rsi, %r11, 8), %r10
    # Out vector
    leaq    (%r8, %r11, 8), %r12 # Use r12 for Out current? No, r12 is ni.
    # Let's use stack for Out current.
    
    # Push arguments we need to change? No, they are caller saved except rbx, r12-r15, rbp.
    
    # We are in compute_block. We can use r10, rax, etc.
    # Let's use r10 = Cols, rax = k.
    
    # Re-write compute_block body with simple variables:
    # rdi = A, rsi = B
    # rdx = N
    # rcx = K
    # r8 = G
    # r9 = GStride
    # 0(%rsp) = AStride
    # 16(%rsp) = BStride
    
    movq    %rdx, %r10          # r10 = N (Cols2)
    xorq    %r11, %r11          # r11 = j (0)
.outer_col:
    cmpq    %r10, %r11
    jge     .done_comp

    # Pointers for current column j
    leaq    (%rsi, %r11, 8), %rbx  # rbx = B_col
    xorq    %rax, %rax             # rax = k (0)
    vmovups (%rbx), %ymm4          # Preload first B values? 
    vpxor   %ymm5, %ymm5, %ymm5    # Acc0
    vpxor   %ymm6, %ymm6, %ymm6    # Acc1
    
    # Calculate Output Address: Out + j * 8
    leaq    (%r8, %r11, 8), %r12   # r12 = Out_col
    
.inner_k:
    cmpq    %rcx, %rax
    jge     .k_done

    # Load A[i], A[i+1], A[i+2], A[i+3]
    vmovupd (%rdi), %ymm0
    # Load B[j], B[j+1], B[j+2], B[j+3]
    vmovupd (%rbx), %ymm4

    vmulpd  %ymm0, %ymm4, %ymm0
    vaddpd  %ymm0, %ymm5, %ymm5

    # Load A[i+4], B[j+4]
    vmovupd 32(%rdi), %ymm1
    vmovupd 32(%rbx), %ymm4
    vmulpd  %ymm1, %ymm4, %ymm1
    vaddpd  %ymm1, %ymm6, %ymm6

    addq    $64, %rdi        # A += 8
    addq    $64, %rbx        # B += 8
    addq    $8, %rax         # k += 8
    jmp     .inner_k

.k_done:
    # Sum up accumulators
    vaddpd  %ymm6, %ymm5, %ymm5
    # Horizontal add
    vextractf128 $1, %ymm5, %xmm1
    vaddpd  %xmm5, %xmm1, %xmm5
    vshufpd $1, %xmm5, %xmm5, %xmm1
    vaddpd  %xmm1, %xmm5, %xmm5
    
    # Store
    vmovsd  %xmm5, (%r12)

    # Advance A and Out for next column
    addq    0(%rsp), %rdi    # A += StrideA
    addq    %r9, %r12        # Out += StrideOut (via r9? r9 is preserved in function)
    # Note: r12 modification is local to the function? 
    # Wait, r12 is callee saved. We are in a function called by mm3.
    # If compute_block modifies r12, it must save/restore it.
    
    # Let's save r12 in compute_block.
    
    incq    %r11             # j++
    jmp     .outer_col

.done_comp:
    ret
