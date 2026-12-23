    .text
    .globl gemver
    .type gemver, @function

# gemver(long n, double alpha, double beta, double *A, const double *u1, const double *v1, const double *u2, const double *v2, double *w, double *x, const double *y, const double *z)
#
# System V x86-64 calling convention:
#   %rdi = n
#   %rsi = alpha
#   %rdx = beta
#   %rcx = A
#   %r8  = u1
#   %r9  = v1
#   (%rsp+8)  = u2
#   (%rsp+16) = v2
#   (%rsp+24) = w
#   (%rsp+32) = x
#   (%rsp+40) = y
#   (%rsp+48) = z

# We need to be careful about which registers are preserved.
# The function should preserve: rbx, rbp, r12-r15, xmm0-xmm15 (well, only xmm0 is special, but let's save what we use).
# Actually, let's think about what we need:
# n (rdi), alpha (rsi), beta (rdx), A (rcx), u1 (r8), v1 (r9)
# From stack: u2, v2, w, x, y, z

# Let's use:
# r12 = n
# r13 = A
# r14 = u1
# r15 = v1
# rbx = u2
# rbp = v2
# r12 can also hold loop variables... let me reorganize.

# Actually, let's save the callee-saved registers we use.
# We'll use: rbx, r12, r13, r14, r15, rbp

gemver:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load arguments
    movq    %rdi, %r12        # r12 = n
    movsd   16(%rsp), %xmm0   # alpha (was in %rsi, but now stack is shifted... wait)
    
    # Wait, after 6 pushes, rsp has moved down by 48 bytes.
    # Original stack layout before pushes:
    #   %rsp+0: return address
    #   %rsp+8: u2
    #   %rsp+16: v2
    #   %rsp+24: w
    #   %rsp+32: x
    #   %rsp+40: y
    #   %rsp+48: z
    #   %rsp+56: red zone maybe...
    
    # After 6 pushes, rsp = old_rsp - 48
    # So:
    #   %rsp+0: r15
    #   %rsp+8: r14
    #   %rsp+16: r13
    #   %rsp+24: r12
    #   %rsp+32: rbx
    #   %rsp+40: rbp
    #   %rsp+48: return address
    #   %rsp+56: u2
    #   %rsp+64: v2
    #   %rsp+72: w
    #   %rsp+80: x
    #   %rsp+88: y
    #   %rsp+96: z

    # Let me redo the argument loading.
    # n was in %rdi, alpha in %rsi, beta in %rdx, A in %rcx, u1 in %r8, v1 in %r9
    # u2, v2, w, x, y, z on stack at %rsp+8, %rsp+16, %rsp+24, %rsp+32, %rsp+40, %rsp+48 (before pushes)
    
    # Let me restart with a cleaner approach.

    # Actually, let me just save what I need and be more careful.

# Let me restart the function body more carefully.

# I'll re-do this. Let me think about the approach:
#
# Phase 1: for i in 0..n-1: for j in 0..n-1: A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]
#   This can be written as: for i: A[i][*] += u1[i]*v1[*] + u2[i]*v2[*]
#   For each row i, we compute u1[i]*v1[j] + u2[i]*v2[j] for all j and add to A[i][j].
#
# Phase 2: for i in 0..n-1: x[i] += beta * sum_j A[j*n+i] * y[j]
#   x[i] += beta * (y^T * column_i_of_A)
#
# Phase 3: for i in 0..n-1: x[i] += z[i]
#
# Phase 4: for i in 0..n-1: w[i] += alpha * sum_j A[i*n+j] * x[j]
#   w[i] += alpha * (row_i_of_A * x)

# Let me rewrite the whole thing cleanly.

    # I already pushed 6 registers. Let me reload properly.
    # Current rsp points to the 6th pushed register.
    # Original arguments:
    #   %rdi = n
    #   %rsi = alpha  
    #   %rdx = beta
    #   %rcx = A
    #   %r8  = u1
    #   %r9  = v1
    #   [%rsp_orig+8] = u2
    #   [%rsp_orig+16] = v2
    #   [%rsp_orig+24] = w
    #   [%rsp_orig+32] = x
    #   [%rsp_orig+40] = y
    #   [%rsp_orig+48] = z
    #
    # After 6 pushes, %rsp = %rsp_orig - 48
    # So original stack args are at %rsp+48+8 = %rsp+56 etc.

    # Load n
    movq    %r12, %r12        # already have n in r12? No, I moved it before. Let me fix.
    
    # Let me just redo this from scratch in the actual assembly.

# OK let me write it properly from the start.

# I'll use a different approach: save only what I need to save, and use the stack for temporary storage of the stack-based arguments.

# Let me rewrite the entire function:

    # I'm in a mess. Let me just write it cleanly.
    
# Actually, I realize I can't easily "restart" since I've already written some instructions. Let me just write the whole thing fresh.
    
    # Let me pop everything and start over in my head, then write the correct code.
    
# Here's my plan:
# 1. Push rbx, rbp, r12, r13, r14, r15 (6 pushes, 48 bytes)
# 2. Store the stack-based args (u2, v2, w, x, y, z) into registers
# 3. Do the computation
# 4. Pop and return

# Let me write it:

    # At this point I've pushed 6 regs. Let me just fix up and continue.
    # The pushes already done: rbp, rbx, r12, r13, r14, r15
    # rsp is now old_rsp - 48
    
    # Load all args into registers
    movq    %rdi, %r12        # r12 = n
    movsd   %rsi, %xmm0       # xmm0 = alpha
    movsd   %rdx, %xmm1       # xmm1 = beta  
    movq    %rcx, %r13        # r13 = A
    movq    %r8,  %r14        # r14 = u1
    movq    %r9,  %r15        # r15 = v1
    movq    56(%rsp), %rbx    # rbx = u2
    movq    64(%rsp), %r8     # r8 = v2 (reusing r8)
    movq    72(%rsp), %r9     # r9 = w (reusing r9)
    movq    80(%rsp), %rcx    # rcx = x (reusing rcx)
    movq    88(%rsp), %rdx    # rdx = y (reusing rdx)
    movq    96(%rsp), %rsi    # rsi = z (reusing rsi)

# Now:
# r12 = n
# xmm0 = alpha
# xmm1 = beta
# r13 = A
# r14 = u1
# r15 = v1
# rbx = u2
# r8  = v2
# r9  = w
# rcx = x
# rdx = y
# rsi = z

# Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
# for i in 0..n-1:
#   load ui1 = u1[i], ui2 = u2[i]
#   for j in 0..n-1:
#     A[i*n+j] += ui1*v1[j] + ui2*v2[j]

    # Let's use rsi as loop counter... but I need rsi for z. Let me use a different reg.
    # I'll use %rax for loop counters, and %r11 for inner loops (caller-saved).
    
    # Phase 1
    xorl    %eax, %eax        # i = 0
.Lphase1_i:
    cmpq    %rax, %r12
    jge     .Lphase1_done
    
    # row_start = A + i*n
    movq    %r12, %r11
    imulq   %rax, %r11
    leaq    (, %r11, 8), %r11   # r11 = i*n*8 (byte offset)... wait, we need A + i*n*8
    # Actually: row_start = A + i*n elements = A + i*n*8 bytes
    # r11 = i*n, then row_ptr = A + r11*8
    # Let me redo:
    # imulq gives r11 = i*n (as 64-bit)
    # then leaq (, %r11, 8), %r11 gives r11 = i*n*8
    # then row_ptr = r13 + r11
    
    # Let me use a cleaner approach:
    # row_offset_bytes = i * n * 8
    # I'll compute i*n in r11, then multiply by 8 using lea or shl
    
    # Actually let me use: movq %rax, %r11; imulq %r12, %r11;  # r11 = i*n
    # then leaq (, %r11, 8), %r11;  # r11 = i*n*8 (but this is a 32x8 shift, need 64-bit)
    # Better: shlq $3, %r11  # r11 *= 8
    
    # Let me restructure:
    # Save i in rax
    # Compute row pointer: r11 = i * n
    #    movq %rax, %r11
    #    imulq %r12, %r11
    #    shlq $3, %r11
    #    addq %r13, %r11    # r11 = A + i*n*8 = row start
    
    # Load u1[i] and u2[i]
    # u1 is at r14, u2 is at rbx
    # u1[i] is at r14 + i*8
    # u2[i] is at rbx + i*8
    
    # I'll use xmm2 = u1[i], xmm3 = u2[i]
    
    # For the inner loop, I'll iterate j from 0 to n-1
    # v1[j] is at r15 + j*8
    # v2[j] is at r8 + j*8
    # A[i*n+j] is at r11 + j*8
    
    # For each j: A_val += u1_i * v1_j + u2_i * v2_j
    
    # Let me use AVX where possible. With AVX2, I can process 2 doubles at a time.
    # But let's keep it simple with SSE2 first, then optimize if easy.
    
    # Actually, let me use SSE2 (one double at a time) for clarity, then I can vectorize later.
    
    # Hmm, but the problem says I may use SSE2, AVX, AVX2. Let me use scalar for now.
    
    # Inner loop: j from 0 to n-1
    # xmm2 = u1[i]
    # xmm3 = u2[i]
    
    # For each j:
    #   load v1_j, v2_j
    #   temp = u1_i * v1_j + u2_i * v2_j
    #   A_row[j] += temp
    
    # Let me use r10 as j counter (caller-saved, fine to clobber)
    
    # Load u1[i] and u2[i]
    leaq    (, %rax, 8), %r10   # r10 = i*8
    movsd   (%r14, %r10), %xmm2 # xmm2 = u1[i]
    movsd   (%rbx, %r10), %xmm3 # xmm3 = u2[i]
    
    # Compute row pointer
    movq    %rax, %r11
    imulq   %r12, %r11
    shlq    $3, %r11
    addq    %r13, %r11          # r11 = A + i*n*8
    
    # Inner loop
    xorl    %ecx, %ecx          # j = 0 (using rcx since it was A before but I moved A to r13)
.Lphase1_j:
    cmpq    %rcx, %r12
    jge     .Lphase1_i_next
    
    leaq    (, %rcx, 8), %r10   # r10 = j*8
    
    # Load v1[j] and v2[j]
    movsd   (%r15, %r10), %xmm4 # xmm4 = v1[j]
    movsd   (%r8,  %r10), %xmm5 # xmm5 = v2[j]
    
    # Compute u1_i * v1_j + u2_i * v2_j
    movsd   %xmm2, %xmm6
    mulsd   %xmm4, %xmm6         # xmm6 = u1[i] * v1[j]
    mulsd   %xmm3, %xmm5         # xmm5 = u2[i] * v2[j]  (reuse xmm5)
    addsd   %xmm5, %xmm6         # xmm6 = u1[i]*v1[j] + u2[i]*v2[j]
    
    # A_row[j] += xmm6
    addsd   %xmm6, (%r11, %r10)
    
    incq    %rcx
    jmp     .Lphase1_j
    
.Lphase1_i_next:
    incq    %rax
    jmp     .Lphase1_i

.Lphase1_done:
    
# Phase 2: x[i] += beta * sum_j A[j*n+i] * y[j]
# for i in 0..n-1:
#   acc = 0
#   for j in 0..n-1:
#     acc += A[j*n+i] * y[j]
#   x[i] += beta * acc

    xorl    %eax, %eax          # i = 0
.Lphase2_i:
    cmpq    %rax, %r12
    jge     .Lphase2_done
    
    # acc = 0
    xorpd   %xmm2, %xmm2
    
    # Inner loop j
    xorl    %ecx, %ecx          # j = 0
.Lphase2_j:
    cmpq    %rcx, %r12
    jge     .Lphase2_i_next
    
    # A[j*n+i] = A + (j*n + i)*8
    movq    %rcx, %r11
    imulq   %r12, %r11
    addq    %rax, %r11
    shlq    $3, %r11
    addq    %r13, %r11          # r11 = &A[j*n+i]
    
    leaq    (, %rcx, 8), %r10   # r10 = j*8
    
    # Load A[j*n+i] and y[j]
    movsd   (%r11), %xmm3       # xmm3 = A[j*n+i]
    movsd   (%rdx, %r10), %xmm4 # xmm4 = y[j]
    
    mulsd   %xmm4, %xmm3        # xmm3 = A[j*n+i] * y[j]
    addsd   %xmm3, %xmm2        # acc += ...
    
    incq    %rcx
    jmp     .Lphase2_j
    
.Lphase2_i_next:
    # x[i] += beta * acc
    mulsd   %xmm1, %xmm2        # xmm2 = beta * acc
    leaq    (, %rax, 8), %r10
    addsd   %xmm2, (%rcx, %r10) # x[i] += ...
    
    incq    %rax
    jmp     .Lphase2_i

.Lphase2_done:
    
# Phase 3: x[i] += z[i]
    xorl    %eax, %eax          # i = 0
.Lphase3_i:
    cmpq    %rax, %r12
    jge     .Lphase3_done
    
    leaq    (, %rax, 8), %r10
    movsd   (%rsi, %r10), %xmm2 # xmm2 = z[i]
    addsd   %xmm2, (%rcx, %r10) # x[i] += z[i]
    
    incq    %rax
    jmp     .Lphase3_i

.Lphase3_done:
    
# Phase 4: w[i] += alpha * sum_j A[i*n+j] * x[j]
# for i in 0..n-1:
#   acc = 0
#   for j in 0..n-1:
#     acc += A[i*n+j] * x[j]
#   w[i] += alpha * acc

    xorl    %eax, %eax          # i = 0
.Lphase4_i:
    cmpq    %rax, %r12
    jge     .Lphase4_done
    
    # acc = 0
    xorpd   %xmm2, %xmm2
    
    # row pointer = A + i*n*8
    movq    %rax, %r11
    imulq   %r12, %r11
    shlq    $3, %r11
    addq    %r13, %r11          # r11 = A + i*n*8
    
    # Inner loop j
    xorl    %ecx, %ecx          # j = 0
.Lphase4_j:
    cmpq    %rcx, %r12
    jge     .Lphase4_i_next
    
    leaq    (, %rcx, 8), %r10   # r10 = j*8
    
    # A[i*n+j] is at r11 + j*8
    # x[j] is at rcx_orig... wait, rcx is the x pointer (I set rcx = x earlier)
    # Actually I set rcx = x at the beginning. Let me check.
    # Yes: movq 80(%rsp), %rcx  # rcx = x
    
    movsd   (%r11, %r10), %xmm3 # xmm3 = A[i*n+j]
    movsd   (%rcx, %r10), %xmm4 # xmm4 = x[j]
    
    mulsd   %xmm4, %xmm3        # xmm3 = A[i*n+j] * x[j]
    addsd   %xmm3, %xmm2        # acc += ...
    
    incq    %rcx
    jmp     .Lphase4_j
    
.Lphase4_i_next:
    # w[i] += alpha * acc
    mulsd   %xmm0, %xmm2        # xmm2 = alpha * acc
    leaq    (, %rax, 8), %r10
    addsd   %xmm2, (%r9, %r10) # w[i] += ...
    
    incq    %rax
    jmp     .Lphase4_i

.Lphase4_done:
    
# Epilogue: pop registers and return
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size gemver, .-gemver
