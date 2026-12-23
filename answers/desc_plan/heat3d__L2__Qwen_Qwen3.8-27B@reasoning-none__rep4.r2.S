.text
.globl heat3d
.type heat3d, @function

# void heat3d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

heat3d:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments into callee-saved registers
    movq    %rdi, %r8       # tsteps -> r8 (caller-saved but we save all we use)
    movq    %rsi, %r9       # n -> r9
    movq    %rdx, %r10      # A -> r10
    movq    %rcx, %r11      # B -> r11

    # Note: r8, r9, r10, r11 are caller-saved, so we need to save them too
    pushq   %r11
    pushq   %r10
    pushq   %r9
    pushq   %r8

    # Recompute into callee-saved registers after saving
    # Let's use r12, r13, r14, r15 for strides/counts
    # and r8, r9, r10, r11 will be restored from stack when needed

    # Actually, let's redo the register allocation more carefully.
    # We'll use:
    #   r12 = n
    #   r13 = 8*n
    #   r14 = 8*n*n
    #   r15 = n-2
    #   r8  = tsteps (loop counter)
    #   r10 = A pointer
    #   r11 = B pointer
    #   rbp = i index
    #   rbx = j index
    #   rax = k index (temporary)
    #   rcx = offset (temporary)

    # Reload arguments (they're still in caller-saved regs since we haven't modified them yet)
    # Actually we pushed them, so let's just pop into callee-saved regs
    popq    %r8       # tsteps
    popq    %r9       # n
    popq    %r10      # A
    popq    %r11      # B

    # Now set up callee-saved registers
    movq    %r9, %r12          # r12 = n
    movq    %r9, %r13
    imulq   %r9, %r13
    salq    $3, %r13           # r13 = 8*n*n
    movq    %r9, %rax
    salq    $3, %rax           # rax = 8*n
    movq    %rax, %r14         # r14 = 8*n
    movq    %r12, %r15
    subq    $2, %r15           # r15 = n-2

    # Load 0.125 into xmm0
    movq    $0x3FC0000000000000, %rax
    movq    %rax, %xmm0

.Ltime_loop:
    # Phase 1: B[i,j,k] = A[i,j,k] + 0.125*(D_i + D_j + D_k) from A
    movq    $1, %rbp           # i = 1
.Li_loop1:
    movq    $1, %rbx           # j = 1
.Lj_loop1:
    movq    $1, %rax           # k = 1
.Lk_loop1:
    # Compute offset = i*(8*n*n) + j*(8*n) + k*8
    # i*r13 + j*r14 + k*8
    movq    %rbp, %rcx
    imulq   %r13, %rcx         # rcx = i * 8*n*n
    movq    %rbx, %rax
    imulq   %r14, %rax         # rax = j * 8*n
    addq    %rax, %rcx         # rcx = i*8nn + j*8n
    movq    %rax, %rax
    # k*8
    movq    $8, %rax
    imulq   %rax, %rax         # wait, rax was j*8n, let me redo
    
    # Let me redo offset computation cleanly
    movq    %rbp, %rax         # rax = i
    imulq   %r13, %rax         # rax = i * 8*n*n
    movq    %rbx, %rcx         # rcx = j
    imulq   %r14, %rcx         # rcx = j * 8*n
    addq    %rcx, %rax         # rax = i*8nn + j*8n
    movq    $8, %rcx
    imulq   %rax, %rcx         # No, I need k*8 separately
    
    # Let me use a different approach:
    # offset_bytes = ((i * n + j) * n + k) * 8
    # = i*n*n*8 + j*n*8 + k*8
    # = i * r13 + j * r14 + k * 8
    
    movq    %rbp, %rax         # rax = i
    imulq   %r13, %rax         # rax = i * 8*n*n
    movq    %rbx, %rcx         # rcx = j  
    imulq   %r14, %rcx         # rcx = j * 8*n
    addq    %rcx, %rax         # rax = i*8nn + j*8n
    # k*8
    movq    $8, %rcx
    # The k index is in... I need to store k somewhere. Let me use %rbx for j and have k in another reg.
    # Let me restructure: use rbp=i, rbx=j, and for k use a local variable.
    # I'll use %rax for k index temporarily.
    
    # Actually, let me restart the loop variable assignment:
    # rbp = i, rbx = j, and I'll use a register for k. Let's use %r11? No, r11 is B.
    # Let me use %r9 for k index (n is in r12, so r9 is free).
    
    # Wait, I already have the structure. Let me just be careful:
    # In the k loop, k goes from 1 to n-2. I'll keep k in %rax.
    
    # Offset computation for current i (rbp), j (rbx), k (rax):
    movq    %rbp, %r9
    imulq   %r13, %r9          # r9 = i * 8*n*n
    movq    %rbx, %rax         # rax = j (overwriting k, need to be careful)
    
    # Hmm, this is getting confusing. Let me use a cleaner approach with pointer arithmetic.
    
    # For a given (i, j), the base pointer for k=0 in that row is:
    #   A + (i*n + j)*n * 8 = A + (i*n*n + j*n) * 8
    # Let's precompute base pointers for each (i,j) row.
    
    # Actually, let me just compute offset each time but use distinct registers:
    # i in rbp, j in rbx, k in a temp. I'll use %r9 for k.
    
.Lk_loop1:
    # k is in %r9, starts at 1
    # offset = i*r13 + j*r14 + k*8
    movq    %rbp, %rax         # rax = i
    imulq   %r13, %rax         # rax = i * 8*n*n
    movq    %rbx, %rcx         # rcx = j
    imulq   %r14, %rcx         # rcx = j * 8*n
    addq    %rcx, %rax         # rax = i*8nn + j*8n
    movq    %r9, %rcx
    salq    $3, %rcx           # rcx = k * 8
    addq    %rcx, %rax         # rax = total offset in bytes
    
    # Load A[i,j,k], A[i,j,k+1], A[i,j,k-1]
    movsd   (%r10,%rax), %xmm1       # A[i,j,k]
    movsd   8(%r10,%rax), %xmm2      # A[i,j,k+1]
    movsd   -8(%r10,%rax), %xmm3     # A[i,j,k-1]
    addsd   %xmm2, %xmm3             # xmm3 = A[i,j,k+1] + A[i,j,k-1]
    addsd   %xmm1, %xmm1             # xmm1 = 2*A[i,j,k]
    subsd   %xmm1, %xmm3             # xmm3 = D_k
    
    # D_j: A[i,j+1,k] at offset + r14, A[i,j-1,k] at offset - r14
    movsd   %r14(%r10,%rax), %xmm4   # A[i,j+1,k]
    movsd   -%r14(%r10,%rax), %xmm5  # A[i,j-1,k]
    addsd   %xmm4, %xmm5             # xmm5 = A[i,j+1,k] + A[i,j-1,k]
    movsd   (%r10,%rax), %xmm1       # A[i,j,k]
    addsd   %xmm1, %xmm1             # xmm1 = 2*A[i,j,k]
    subsd   %xmm1, %xmm5             # xmm5 = D_j
    
    # D_i: A[i+1,j,k] at offset + r13, A[i-1,j,k] at offset - r13
    movsd   %r13(%r10,%rax), %xmm6   # A[i+1,j,k]
    movsd   -%r13(%r10,%rax), %xmm7  # A[i-1,j,k]
    addsd   %xmm6, %xmm7             # xmm7 = A[i+1,j,k] + A[i-1,j,k]
    movsd   (%r10,%rax), %xmm1       # A[i,j,k]
    addsd   %xmm1, %xmm1             # xmm1 = 2*A[i,j,k]
    subsd   %xmm1, %xmm7             # xmm7 = D_i
    
    # Sum all D's
    addsd   %xmm3, %xmm5             # xmm5 = D_k + D_j
    addsd   %xmm7, %xmm5             # xmm5 = D_k + D_j + D_i
    
    # B[i,j,k] = A[i,j,k] + 0.125 * sum
    movsd   (%r10,%rax), %xmm1       # A[i,j,k]
    mulsd   %xmm0, %xmm5             # xmm5 = 0.125 * sum
    addsd   %xmm5, %xmm1             # xmm1 = result
    
    # Store to B
    movsd   %xmm1, (%r11,%rax)
    
    # Increment k
    addq    $1, %r9
    cmpq    %r15, %r9
    jle     .Lk_loop1
    
    # Next j
    addq    $1, %rbx
    movq    $1, %r9
    cmpq    %r15, %rbx
    jle     .Lj_loop1
    
    # Next i
    addq    $1, %rbp
    movq    $1, %rbx
    cmpq    %r15, %rbp
    jle     .Li_loop1

    # Phase 2: A[i,j,k] = B[i,j,k] + 0.125*(D_i + D_j + D_k) from B
    movq    $1, %rbp           # i = 1
.Li_loop2:
    movq    $1, %rbx           # j = 1
    movq    $1, %r9            # k = 1
.Lj_loop2:
    movq    $1, %r9            # k = 1
.Lk_loop2:
    # Offset computation same as before
    movq    %rbp, %rax         # rax = i
    imulq   %r13, %rax         # rax = i * 8*n*n
    movq    %rbx, %rcx         # rcx = j
    imulq   %r14, %rcx         # rcx = j * 8*n
    addq    %rcx, %rax         # rax = i*8nn + j*8n
    movq    %r9, %rcx
    salq    $3, %rcx           # rcx = k * 8
    addq    %rcx, %rax         # rax = total offset in bytes
    
    # Load B[i,j,k], B[i,j,k+1], B[i,j,k-1]
    movsd   (%r11,%rax), %xmm1       # B[i,j,k]
    movsd   8(%r11,%rax), %xmm2      # B[i,j,k+1]
    movsd   -8(%r11,%rax), %xmm3     # B[i,j,k-1]
    addsd   %xmm2, %xmm3             # xmm3 = B[i,j,k+1] + B[i,j,k-1]
    addsd   %xmm1, %xmm1             # xmm1 = 2*B[i,j,k]
    subsd   %xmm1, %xmm3             # xmm3 = D_k
    
    # D_j
    movsd   %r14(%r11,%rax), %xmm4   # B[i,j+1,k]
    movsd   -%r14(%r11,%rax), %xmm5  # B[i,j-1,k]
    addsd   %xmm4, %xmm5             # xmm5 = B[i,j+1,k] + B[i,j-1,k]
    movsd   (%r11,%rax), %xmm1       # B[i,j,k]
    addsd   %xmm1, %xmm1             # xmm1 = 2*B[i,j,k]
    subsd   %xmm1, %xmm5             # xmm5 = D_j
    
    # D_i
    movsd   %r13(%r11,%rax), %xmm6   # B[i+1,j,k]
    movsd   -%r13(%r11,%rax), %xmm7  # B[i-1,j,k]
    addsd   %xmm6, %xmm7             # xmm7 = B[i+1,j,k] + B[i-1,j,k]
    movsd   (%r11,%rax), %xmm1       # B[i,j,k]
    addsd   %xmm1, %xmm1             # xmm1 = 2*B[i,j,k]
    subsd   %xmm1, %xmm7             # xmm7 = D_i
    
    # Sum
    addsd   %xmm3, %xmm5             # xmm5 = D_k + D_j
    addsd   %xmm7, %xmm5             # xmm5 = D_k + D_j + D_i
    
    # A[i,j,k] = B[i,j,k] + 0.125 * sum
    movsd   (%r11,%rax), %xmm1       # B[i,j,k]
    mulsd   %xmm0, %xmm5             # xmm5 = 0.125 * sum
    addsd   %xmm5, %xmm1             # xmm1 = result
    
    # Store to A
    movsd   %xmm1, (%r10,%rax)
    
    # Increment k
    addq    $1, %r9
    cmpq    %r15, %r9
    jle     .Lk_loop2
    
    # Next j
    addq    $1, %rbx
    movq    $1, %r9
    cmpq    %r15, %rbx
    jle     .Lj_loop2
    
    # Next i
    addq    $1, %rbp
    movq    $1, %rbx
    cmpq    %r15, %rbp
    jle     .Li_loop2

    # Next time step
    decq    %r8
    jne     .Ltime_loop

    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size heat3d, .-heat3d
