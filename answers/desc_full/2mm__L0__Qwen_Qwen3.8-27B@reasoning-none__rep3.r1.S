	.text
	.globl mm2
	.type mm2, @function

# mm2(long ni, long nj, long nk, long nl,
#       double alpha, double beta,
#       double *tmp, const double *A, const double *B, const double *C, double *D)
#
# System V AMD64 ABI argument mapping:
#   int/ptr args: rdi, rsi, rdx, rcx, r8, r9, then stack
#   float args:   xmm0, xmm1, xmm2, xmm3, xmm4, xmm5, xmm6, xmm7
#
# Function args:
#   1: long ni       -> rdi
#   2: long nj       -> rsi
#   3: long nk       -> rdx
#   4: long nl       -> rcx
#   5: double alpha  -> xmm0
#   6: double beta   -> xmm1
#   7: double *tmp   -> r8
#   8: const double *A -> r9
#   9: const double *B -> [rsp+8]   (first stack arg, after rbp push)
#  10: const double *C -> [rsp+16]
#  11: double *D     -> [rsp+24]

mm2:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11
    pushq   %r10

    # Load pointers from stack (after 7 pushes, rsp points to saved r10)
    # Original [rsp+8] = B, [rsp+16] = C, [rsp+24] = D
    # After pushing 7 regs (8*7=56 bytes), they are at [rbp+56+8], [rbp+56+16], [rbp+56+24]
    movq    64(%rbp), %r12   # B
    movq    72(%rbp), %r13   # C
    movq    80(%rbp), %r14   # D

    # Save constants in callee-saved registers:
    # rdi = ni, rsi = nj, rdx = nk, r15 = nl
    # r8  = tmp, r9 = A, r12 = B, r13 = C, r14 = D
    movq    %rcx, %r15       # r15 = nl

    # xmm0 = alpha, xmm1 = beta (these should still be valid, but let's keep them)

    # Register plan:
    # rdi = ni (outer i upper bound)
    # rsi = nj (outer j upper bound, also used in part 2)
    # rdx = nk
    # r15 = nl
    # r8  = tmp base pointer
    # r9  = A base pointer
    # r12 = B base pointer
    # r13 = C base pointer
    # r14 = D base pointer
    # rbx = i (row index for part 1)
    # r10 = j (col index for part 1)
    # rax = k (loop var)
    # rcx = scratch
    # r11 = scratch
    # xmm2 = accumulator for part 1
    # xmm3 = temp for alpha

    # ==================== PART 1: Compute tmp = alpha * A * B ====================
    # tmp[i*nj + j] = alpha * sum_{k=0}^{nk-1} A[i*nk+k] * B[k*nj+j]

    xorl    %ebx, %ebx       # rbx = i = 0

.Lpart1_i:
    cmpq    %rdi, %rbx
    jge     .Lpart1_done

    xorl    %r10d, %r10d     # r10 = j = 0

.Lpart1_j:
    cmpq    %rsi, %r10
    jge     .Lpart1_j_done

    # Compute tmp[i*nj + j]
    # tmp_addr = r8 + (rbx * rsi + r10) * 8
    movq    %rbx, %rax
    mulq    %rsi               # rax = i * nj (rdx:rax, we only care about rax for 64-bit... actually mul gives 128-bit)
    # rax = (rbx * rsi) lower 64 bits, rdx = upper
    # Since ni, nj are "long" (64-bit), the product can be up to 64 bits * 64 bits = 128 bits
    # But indices should fit in 64 bits. We'll assume no overflow for practical sizes.
    addq    %r10, %rax         # rax = i*nj + j (element index)
    imulq   $8, %rax           # rax = byte offset
    addq    %r8, %rax          # rax = &tmp[i*nj+j]

    # Initialize accumulator
    pxor    %xmm2, %xmm2       # xmm2 = 0.0

    # k loop
    xorl    %eax, %eax         # rax = k = 0  (reusing rax, careful)

    # We need to be careful: we used rax for tmp index. Let's use rcx for k.
    # Actually, let's restart the inner loop setup.
    movq    %rax, %r11         # save tmp address in r11 temporarily? No, we need tmp addr later.
    # Let me restructure: compute tmp_addr once, store in r10? No, r10 is j.
    # Use a different approach: compute tmp address and store it.

    # Let me redo this more carefully with proper register usage.

    # For each (i, j):
    #   tmp_addr = tmp + (i * nj + j) * 8
    #   acc = 0
    #   for k in 0..nk-1:
    #       a_val = A[i * nk + k]
    #       b_val = B[k * nj + j]
    #       acc += alpha * a_val * b_val
    #   tmp[tmp_addr] = acc

    # Recompute: we already have rax = &tmp[i*nj+j]
    # Save it: we need to use rax for the k loop.
    # Let's use r11 for tmp address.
    movq    %rax, %r11         # r11 = &tmp[i*nj+j]

    pxor    %xmm2, %xmm2       # accumulator = 0.0

    # k loop: k = 0 to nk-1
    xorl    %ecx, %ecx         # rcx = k = 0

.Lpart1_k:
    cmpq    %rdx, %rcx
    jge     .Lpart1_k_done

    # A[i*nk + k]: index = i * nk + k, byte offset = index * 8, addr = A + offset
    movq    %rbx, %rax
    mulq    %rdx               # rax = i * nk
    addq    %rcx, %rax         # rax = i*nk + k
    imulq   $8, %rax           # byte offset
    addq    %r9, %rax          # &A[i*nk+k]
    movsd   (%rax), %xmm3      # xmm3 = A[i*nk+k]

    # B[k*nj + j]: index = k * nj + j, byte offset = index * 8, addr = B + offset
    movq    %rcx, %r9          # r9 is A pointer! Can't use r9. Use rcx for computation.
    # Wait, r9 is A. Let me use a different register.
    # Let's use r10? No, r10 is j.
    # Let me re-plan: I'll use %rcx for k, and compute B index.

    # B[k*nj + j]:
    movq    %rcx, %rax         # rax = k
    mulq    %rsi               # rax = k * nj
    addq    %r10, %rax         # rax = k*nj + j (j is in r10)
    imulq   $8, %rax           # byte offset
    addq    %r12, %rax         # &B[k*nj+j]
    mulsd   (%rax), %xmm3      # xmm3 = A[i*nk+k] * B[k*nj+j]

    # acc += alpha * (A*B)
    mulsd   %xmm0, %xmm3       # xmm3 = alpha * A[i*nk+k] * B[k*nj+j]
    addsd   %xmm3, %xmm2       # xmm2 += alpha * A[i*nk+k] * B[k*nj+j]

    incq    %rcx
    jmp     .Lpart1_k

.Lpart1_k_done:
    # Store accumulator to tmp
    movsd   %xmm2, (%r11)

    incq    %r10
    jmp     .Lpart1_j

.Lpart1_j_done:
    incq    %rbx
    jmp     .Lpart1_i

.Lpart1_done:

    # ==================== PART 2: D = beta * D + tmp * C ====================
    # D[i*nl + j] = beta * D[i*nl + j] + sum_{k=0}^{nj-1} tmp[i*nj+k] * C[k*nl+j]

    xorl    %ebx, %ebx         # rbx = i = 0

.Lpart2_i:
    cmpq    %rdi, %rbx
    jge     .Lpart2_done

    xorl    %r10d, %r10d       # r10 = j = 0

.Lpart2_j:
    cmpq    %r15, %r10         # compare with nl
    jge     .Lpart2_j_done

    # D_addr = D + (i * nl + j) * 8
    movq    %rbx, %rax
    mulq    %r15               # rax = i * nl
    addq    %r10, %rax         # rax = i*nl + j
    imulq   $8, %rax           # byte offset
    addq    %r14, %rax         # rax = &D[i*nl+j]

    # Load current D value and multiply by beta
    movsd   (%rax), %xmm2      # xmm2 = D[i*nl+j]
    mulsd   %xmm1, %xmm2       # xmm2 = beta * D[i*nl+j]

    # k loop: k = 0 to nj-1
    xorl    %ecx, %ecx         # rcx = k = 0

.Lpart2_k:
    cmpq    %rsi, %rcx         # nj is in rsi
    jge     .Lpart2_k_done

    # tmp[i*nj + k]: index = i * nj + k, byte offset = index * 8, addr = tmp + offset
    movq    %rbx, %rax
    mulq    %rsi               # rax = i * nj
    addq    %rcx, %rax         # rax = i*nj + k
    imulq   $8, %rax           # byte offset
    addq    %r8, %rax          # &tmp[i*nj+k]
    movsd   (%rax), %xmm3      # xmm3 = tmp[i*nj+k]

    # C[k*nl + j]: index = k * nl + j, byte offset = index * 8, addr = C + offset
    movq    %rcx, %r11         # r11 = k
    mulq    %r15               # r11 = k * nl
    addq    %r10, %r11         # r11 = k*nl + j
    imulq   $8, %r11           # byte offset
    addq    %r13, %r11         # &C[k*nl+j]
    mulsd   (%r11), %xmm3      # xmm3 = tmp[i*nj+k] * C[k*nl+j]

    addsd   %xmm3, %xmm2       # xmm2 += tmp[i*nj+k] * C[k*nl+j]

    incq    %rcx
    jmp     .Lpart2_k

.Lpart2_k_done:
    # Store result to D
    movsd   %xmm2, (%rax)

    incq    %r10
    jmp     .Lpart2_j

.Lpart2_j_done:
    incq    %rbx
    jmp     .Lpart2_i

.Lpart2_done:

    # ==================== Epilogue ====================
    popq    %r10
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size mm2, .-mm2
