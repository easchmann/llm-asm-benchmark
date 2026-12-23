# atax function implementation
# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
#
# System V x86-64 calling convention:
#   %rdi = m
#   %rsi = n
#   %rdx = A
#   %rcx = x
#   %r8  = y
#   %r9  = tmp
#
# Memory:
#   A: m x n row-major, A[i*n + j]
#   x: n elements
#   y: n elements (output)
#   tmp: m elements (scratch)
#
# Algorithm:
#   1. Zero out y[0..n-1]
#   2. For each row i in 0..m-1:
#      a. Compute tmp[i] = sum_j A[i][j] * x[j]
#      b. For each column j in 0..n-1:
#         y[j] += A[i][j] * tmp[i]

    .text
    .globl atax
    .type atax, @function

atax:
    # Save callee-saved registers we'll use
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    movq    %rsp, %rbp

    # Arguments:
    # %rdi = m
    # %rsi = n
    # %rdx = A
    # %rcx = x
    # %r8  = y
    # %r9  = tmp

    # Save key values in callee-saved registers
    movq    %rdi, %r12    # r12 = m
    movq    %rsi, %r13    # r13 = n
    movq    %rdx, %r14    # r14 = A
    movq    %rcx, %r15    # r15 = x
    # r8 = y, r9 = tmp (these are caller-saved but we need them throughout)
    # Let's save y and tmp too
    movq    %r8, %rbx     # rbx = y
    # r9 = tmp, but r9 is caller-saved. Let's use a different approach.
    # Actually, let's just save everything we need.
    # r12 = m, r13 = n, r14 = A, r15 = x
    # We'll keep y in rbx and tmp in a callee-saved register.
    # Let's use r11 or something. Actually, let's just be careful.
    # We have r12, r13, r14, r15, rbx, rbx is y.
    # For tmp, let's use... we need one more. Let's reorganize.

    # Let me reorganize register usage:
    # r12 = m
    # r13 = n
    # r14 = A
    # r15 = x
    # rbx = y
    # We need tmp. Let's save tmp in... we can reload from stack if needed,
    # but it's better to keep in a register. Let's use r10? No, that's caller-saved.
    # We already have 6 pushq, so we have rbx, r12, r13, r14, r15 saved.
    # Let's push one more for tmp.
    # Actually, let's just reload tmp from the argument slot. In System V,
    # integer/pointer arguments 1-6 are in rdi, rsi, rdx, rcx, r8, r9.
    # We can reload from the stack if we need to, but the stack might have been
    # modified. Better to save it.

    # Let's push tmp (r9) as well
    pushq   %r9           # save tmp pointer
    movq    %r9, %r10     # r10 = tmp (caller-saved, but we won't overwrite it... 
    # actually r10 is caller-saved so we should save it if we use it. Let's just use r9 directly
    # since we saved it on stack. Or better, let's just keep it in r9 and be careful.
    # Actually, we already pushed r9, so we can pop it at the end. Let's just use r9 throughout.

    # Step 1: Zero out y[0..n-1]
    # y is in rbx, n is in r13
    # We'll use a loop to zero y. Use SSE2/AVX for efficiency.

    # Zero y: n doubles = 8n bytes
    # Use movdqu with zero for chunks of 16 or 32 bytes (2 or 4 doubles)
    # n >= 1, so at least 1 double.

    # Let's zero y using AVX if possible, but let's keep it simple with a loop.
    # Actually, let's just use a simple loop with scalar or small vector ops.

    # Zero y[0..n-1]
    movq    %r13, %rcx    # rcx = n (loop counter for zeroing)
    movq    %rbx, %rdi    # rdi = y pointer
    # We'll zero in chunks of 4 doubles (32 bytes) using AVX, then handle remainder
    # But n could be small. Let's do a simple loop.

    # Simple approach: zero each element
    # But that's slow. Let's use vector ops.

    # Zero using 32-byte (4 double) chunks with AVX
    xorps   %xmm0, %xmm0  # zero xmm0
    # Actually, let's just use a loop that zeros 1 double at a time for simplicity,
    # or use vector stores.

    # Let's use a while loop:
    # while (count > 0) {
    #     zero up to 4 doubles at a time
    # }

    # Simpler: just loop with scalar store
    # But that's O(n) stores which is fine.

    # Actually, let's use AVX to zero 4 doubles at a time
    vpxor   %ymm0, %ymm0, %ymm0   # zero ymm0
    movq    %r13, %rcx    # rcx = n
    leaq    (%rbx, %r13, 4), %r11  # not needed
    # Let's do:
    # n is number of doubles. Each double is 8 bytes.
    # Number of 32-byte chunks = n / 4
    # Remainder = n % 4

    movq    %r13, %rcx    # rcx = n
    andq    $~3, %rcx     # rcx = n AND ~3 = 4 * floor(n/4)
    # Now rcx = number of doubles that are multiple of 4
    movq    %rbx, %r11    # r11 = current pointer to y
    .Lzero_loop:
    cmpq    $0, %rcx
    je      .Lzero_done
    vmovupd %ymm0, (%r11)    # store 4 zeros (32 bytes)
    addq    $32, %r11
    subq    $4, %rcx
    jmp     .Lzero_loop
.Lzero_done:
    # Now handle remainder: original_n - (n AND ~3) elements
    # remainder = n - (n & ~3) = n & 3
    movq    %r13, %rcx
    andq    $3, %rcx        # rcx = n & 3 = remainder
    .Lzero_rem:
    cmpq    $0, %rcx
    je      .Lzero_rem_done
    movq    $0, (%r11)      # store zero double
    addq    $8, %r11
    subq    $1, %rcx
    jmp     .Lzero_rem
.Lzero_rem_done:

    # Step 2: Main loop over rows i = 0 to m-1
    # r12 = m
    movq    $0, %rcx        # rcx = i (row index)
    .Lrow_loop:
    cmpq    %r12, %rcx
    jge     .Lrow_loop_end

    # For row i:
    # a. Compute tmp[i] = sum_j A[i][j] * x[j]
    #    A[i][j] is at A + i*n + j, x[j] is at x + j
    #    So A row pointer = A + i*n

    # Compute A row start: A + i * n
    movq    %r12, %rax
    mulq    %r13            # rax = i * n  (i in rcx, n in r13)
    # Wait, rax was clobbered by mul. Let's redo:
    # Actually, mulq %r13 multiplies rax by r13. But we want i * n where i is rcx.
    movq    %rcx, %rax
    imulq   %r13, %rax      # rax = i * n
    leaq    (%r14, %rax, 1), %rax  # rax = A + i*n = pointer to A[i][0]

    # Now compute dot product: sum_{j=0}^{n-1} A[i][j] * x[j]
    # A[i][j] at rax + j*8, x[j] at r15 + j*8
    # Result stored in a register, then stored to tmp[i]

    # Let's accumulate using SSE2. We can do 2 doubles at a time with mulsd,
    # or use AVX for 4 doubles at a time.
    # Let's use AVX: process 4 doubles at a time.

    # Initialize accumulators
    vpxor   %ymm0, %ymm0, %ymm0   # ymm0 = 0
    vpxor   %ymm1, %ymm1, %ymm1   # ymm1 = 0

    movq    %r13, %r11      # r11 = n (number of elements to process)
    andq    $~3, %r11       # r11 = n AND ~3 = 4 * floor(n/4)
    movq    %rax, %rdi      # rdi = A row pointer
    movq    %r15, %rsi      # rsi = x pointer

    .Ldot4:
    cmpq    $0, %r11
    je      .Ldot4_done
    # Load 4 doubles from A row
    vmovupd (%rdi), %ymm2
    addq    $32, %rdi
    # Load 4 doubles from x
    vmovupd (%rsi), %ymm3
    addq    $32, %rsi
    # Multiply: ymm2 * ymm3
    vmulpd  %ymm3, %ymm2, %ymm2
    # Add to accumulator
    vaddpd  %ymm2, %ymm0, %ymm0
    subq    $4, %r11
    jmp     .Ldot4
.Ldot4_done:

    # Handle remainder
    movq    %r13, %r11
    andq    $3, %r11        # r11 = n & 3
    # rdi points to A[i][n - remainder], rsi points to x[n - remainder]
    # We need to add each remaining product
    # Let's handle one at a time for simplicity
    .Ldot_rem:
    cmpq    $0, %r11
    je      .Ldot_rem_done
    # Load one double from A row
    movsd   (%rdi), %xmm2
    addq    $8, %rdi
    # Load one double from x
    movsd   (%rsi), %xmm3
    addq    $8, %rsi
    # Multiply
    mulsd   %xmm3, %xmm2
    # Add to low element of ymm0
    addsd   %xmm2, %xmm0
    subq    $1, %r11
    jmp     .Ldot_rem
.Ldot_rem_done:

    # Now ymm0 contains the dot product split across 4 doubles.
    # We need to sum all 4 elements of ymm0 into a single scalar.
    # ymm0 = [d0, d1, d2, d3] where d0 is in lanes 0-1, d1 in lanes 2-3? 
    # Actually, ymm0 has 4 doubles: element 0 at bytes 0-7, element 1 at 8-15,
    # element 2 at 16-23, element 3 at 24-31.
    # For horizontal sum of 4 doubles:
    # Move upper 2 doubles to xmm and add.

    # Extract high 2 doubles
    # Use vextractf128 to get the high 128 bits
    vextractf128 $1, %ymm0, %xmm1
    addpd   %xmm1, %xmm0
    # Now xmm0 has 2 doubles: [d0+d2, d1+d3]
    # Shuffle to add them
    # Use shufpd to swap and add
    # Or: unpackhpd and unpacklpd
    # Simpler: 
    # Move the second double to another register and add
    # Let's use: 
    movhlps %xmm0, %xmm1     # xmm1 = upper double of xmm0 = d1+d3
    addsd   %xmm1, %xmm0     # xmm0 = (d0+d2) + (d1+d3) = total sum

    # Store to tmp[i]
    # tmp is in r9 (we saved it on stack earlier, but r9 still holds it since we didn't modify it)
    # tmp[i] = tmp + i*8
    movq    %rcx, %rax
    imulq   $8, %rax
    leaq    (%r9, %rax, 1), %rax
    movsd   %xmm0, (%rax)

    # b. For each column j: y[j] += A[i][j] * tmp[i]
    # tmp[i] is in xmm0 (scalar)
    # We need to iterate over j = 0 to n-1
    # A[i][j] is at A_row + j*8
    # y[j] is at y + j*8

    # Reload A row pointer (we modified rdi during dot product)
    movq    %rcx, %rax
    imulq   %r13, %rax
    leaq    (%r14, %rax, 1), %rax  # rax = A row pointer again

    # tmp[i] value in xmm0
    # We'll broadcast it or just multiply each element

    # Process 4 at a time
    movq    %r13, %r11      # r11 = n
    andq    $~3, %r11       # r11 = 4 * floor(n/4)
    movq    %rax, %rdi      # rdi = A row pointer
    movq    %rbx, %rsi      # rsi = y pointer

    # Broadcast xmm0 to ymm for multiplication
    # We can use vbroadcastsd or just multiply element by element
    # Let's broadcast
    vbroadcastsd (%rax), %ymm2   # wait, that's not right. We want to broadcast xmm0.
    # Actually, let's just store xmm0 to a scratch location or use another approach.
    # Simpler: use mulsd for each element, or use AVX with broadcast.
    # Let's use: vcvtsd2psd or just multiply with a scalar.
    # Actually, we can use:
    #   vmovsd xmm0, to a YMM register broadcasted
    # Let's just do it element by element for the remainder and use AVX for 4-at-a-time.
    # For AVX 4-at-a-time, we need to broadcast the scalar.
    
    # Let's broadcast xmm0 to ymm3
    # We can do: vcvtps2pd? No. 
    # Simplest: 
    #   vmovsd to memory and then broadcast? That's slow.
    # Alternative: use mulsd in a loop. For the inner loop, n could be large.
    # Let's use: create a YMM register with all 4 lanes = xmm0 value.
    # We can use: 
    #   vpshufd or vpermpd to replicate.
    # Or simply: 
    #   vmovddup? No, that's for vectors.
    # Let's just use: 
    #   vcvtsd2psd? No.
    # OK, let's just use a different approach: multiply each loaded double by xmm0 using mulsd,
    # which works with scalar or vector? mulsd only multiplies low double.
    # 
    # Let's use: 
    #   Load 4 doubles from A into ymm2
    #   Multiply by a ymm register containing tmp[i] in all 4 lanes
    #   Add to ymm0 loaded from y
    #   Store back to y
    #
    # To get tmp[i] in all 4 lanes of a YMM register:
    #   We can use vbroadcastsd from a memory location. Let's store xmm0 to a temporary stack location.

    # Store xmm0 to stack
    subq    $16, %rsp
    movsd   %xmm0, (%rsp)
    
    .Lscale4:
    cmpq    $0, %r11
    je      .Lscale4_done
    # Broadcast tmp[i] to ymm3
    vbroadcastsd (%rsp), %ymm3
    # Load 4 doubles from A row
    vmovupd (%rdi), %ymm2
    addq    $32, %rdi
    # Multiply
    vmulpd  %ymm3, %ymm2, %ymm2
    # Load 4 doubles from y
    vmovupd (%rsi), %ymm1
    addq    $32, %rsi
    # Add
    vaddpd  %ymm2, %ymm1, %ymm1
    # Store back to y
    vmovupd %ymm1, (%rsi, -32)
    subq    $4, %r11
    jmp     .Lscale4
.Lscale4_done:

    # Handle remainder
    movq    %r13, %r11
    andq    $3, %r11
    .Lscale_rem:
    cmpq    $0, %r11
    je      .Lscale_rem_done
    # Load one double from A
    movsd   (%rdi), %xmm2
    addq    $8, %rdi
    # Multiply by tmp[i]
    mulsd   %xmm0, %xmm2
    # Load y[j]
    movsd   (%rsi), %xmm1
    addq    $8, %rsi
    # Add
    addsd   %xmm2, %xmm1
    # Store
    movsd   %xmm1, (%rsi, -8)
    subq    $1, %r11
    jmp     .Lscale_rem
.Lscale_rem_done:

    # Clean up stack temporary
    addq    $16, %rsp

    # Next row
    addq    $1, %rcx
    jmp     .Lrow_loop
.Lrow_loop_end:

    # Epilogue
    popq    %r9
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size atax, .-atax
    .section .note.GNU-stack,"",@progbits
