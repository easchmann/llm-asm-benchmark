# jacobi1d: void jacobi1d(long tsteps, long n, double *A, double *B)
# System V AMD64 ABI
# %rdi = tsteps
# %rsi = n
# %rdx = A
# %rcx = B

    .file   "jacobi1d.S"
    .globl  jacobi1d
    .type   jacobi1d, @function

    .section .rodata
    .align 8
.L_one_third:
    .quad   0x3FC5555555555555   # 1.0 / 3.0

    .section .text
    .globl  jacobi1d
    .type   jacobi1d, @function
jacobi1d:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13

    # Save arguments to callee-saved / convenient registers
    # %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B
    movq    %rdi, %rax        # %rax = tsteps (outer loop counter)
    movq    %rsi, %r11        # %r11 = n
    movq    %rdx, %r12        # %r12 = A (original)
    movq    %rcx, %r13        # %r13 = B (original)

    # If n < 3, return immediately
    cmpq    $3, %r11
    jl      .L_exit

    # Load constant 1/3.0 into %xmm3
    movupd  .L_one_third(%rip), %xmm3

    # Outer loop: for (step = 0; step < tsteps; step++)
    # %rax is the loop counter (tsteps)
.L_outer_loop:
    # Phase 1: Compute B[1..n-2] from A
    # Src = A (%r12), Dst = B (%r13)
    movq    %r12, %rdx        # Src pointer for inner loop
    movq    %r13, %rcx        # Dst pointer for inner loop
    call    .L_compute_stencil

    # Phase 2: Compute A[1..n-2] from B
    # Src = B (%r13), Dst = A (%r12)
    movq    %r13, %rdx        # Src pointer for inner loop
    movq    %r12, %rcx        # Dst pointer for inner loop
    call    .L_compute_stencil

    # Decrement outer loop counter
    decq    %rax
    jnz     .L_outer_loop

    jmp     .L_exit

# .L_compute_stencil
# Input:
#   %rdx = Src base pointer
#   %rcx = Dst base pointer
#   %r11 = n
#   %xmm3 = 1.0/3.0
# Computes Dst[i] = (Src[i-1] + Src[i] + Src[i+1]) / 3 for i in 1..n-2
# Uses %r8, %r9, %r10 as scratch
# Uses %xmm0, %xmm1, %xmm2 as scratch
.L_compute_stencil:
    # Calculate number of interior elements: count = n - 2
    leaq    -2(%r11), %r10    # %r10 = n - 2

    # If count == 0, return
    cmpq    $0, %r10
    je      .L_stencil_done

    # If count is odd, handle the last element scalar
    andq    $1, %r10
    je      .L_vec_loop_start

    # Scalar handling for the last element (index n-2)
    # i = n - 2
    # Src indices: i-1 = n-3, i = n-2, i+1 = n-1
    # Dst index: i = n-2

    # Load Src[n-3], Src[n-2], Src[n-1]
    # Address for Src[n-3] = Src + 8*(n-3)
    # Address for Src[n-2] = Src + 8*(n-2)
    # Address for Src[n-1] = Src + 8*(n-1)

    # Let's calculate base address for the triplet ending at n-1
    # We can just use the pointers.
    movq    %rdx, %r8         # %r8 = Src base

    # Calculate offset for i-1 (n-3)
    # 8 * (n-3)
    leaq    -16(%rdx), %r9    # r9 = Src + 8*(n-1) - 16 = Src + 8*(n-3)? 
    # Wait. 8*(n-1) is offset for n-1.
    # We need 8*(n-3), 8*(n-2), 8*(n-1).
    # Let's just compute them directly.
    
    # Offset for n-1: 8*(n-1)
    # We have n in %r11.
    # Let's reload n to be safe? No, %r11 is still n.
    
    # Calculate pointer to Src[n-1]
    leaq    -8(%rdx), %r8     # No, let's use a cleaner method.
    
    # Let's just use the fact that we are doing the last element.
    # Let's re-calculate count as n-2.
    # If we are here, count (n-2) was odd.
    # We want to process i = n-2.
    
    # Address of Src[i] = Src + 8*(n-2)
    # Address of Src[i-1] = Src + 8*(n-3)
    # Address of Src[i+1] = Src + 8*(n-1)
    
    # Let's compute these addresses.
    # We can use %r10 which currently holds 1 (from andq $1, %r10). We need to restore count or just use n.
    # Let's use %r11 (n).
    
    # i = n - 2
    # src_i_1 = Src + 8*(n-3)
    # src_i   = Src + 8*(n-2)
    # src_i_1_plus = Src + 8*(n-1)
    
    # Let's just load from Src + 8*(n-3) to Src + 8*(n-1) which is 3 doubles.
    # We can load two, then one? Or just do 3 scalar loads.
    
    # Offset for i-1: 8*(n-3)
    # We can compute this as: 8*n - 24.
    # Or simpler:
    # Ptr to Src[n-1] is Src + 8*(n-1).
    # Let's get that first.
    leaq    -8(%rdx), %r8     # This is wrong.
    
    # Let's do it step by step.
    # rdx = Src base.
    # n is in r11.
    # We want indices n-3, n-2, n-1.
    
    # Let's use %r8 as a temporary pointer.
    # Calculate address of Src[n-1]
    # 8*(n-1) = 8*n - 8
    # We can do:
    leaq    (%rdx, %r11, 8), %r8  # r8 = Src + 8*n
    subq    $8, %r8                # r8 = Src + 8*n - 8 = Src + 8*(n-1)
    
    # Now we have pointer to Src[n-1] in %r8.
    # Src[n-2] is at %r8 - 8
    # Src[n-3] is at %r8 - 16
    
    # Load the three values
    movsd   -16(%r8), %xmm0   # Src[n-3]
    movsd   -8(%r8), %xmm1    # Src[n-2]
    movsd   (%r8), %xmm2      # Src[n-1]
    
    # Sum them
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    
    # Multiply by 1/3
    mulsd   %xmm3, %xmm0
    
    # Store to Dst[n-2]
    # Dst[n-2] address = Dst + 8*(n-2) = (Dst + 8*(n-1)) - 8
    # We need to calculate Dst + 8*(n-1) - 8.
    leaq    (%rcx, %r11, 8), %r8  # r8 = Dst + 8*n
    subq    $16, %r8               # r8 = Dst + 8*n - 16 = Dst + 8*(n-2)
    movsd   %xmm0, (%r8)
    
    # Decrement count by 1
    # We need to update the count for the vector loop.
    # Original count = n-2. We processed 1. Remaining = n-3.
    # But wait, if n-2 was odd, n-3 is even.
    # So remaining count is even.
    leaq    -3(%r11), %r10    # %r10 = n - 3 (remaining count)
    
    # Check if remaining count is 0
    cmpq    $0, %r10
    je      .L_stencil_done

.L_vec_loop_start:
    # If we jumped here from the odd check, %r10 still holds n-2 (which is even).
    # If we fell through, %r10 holds n-3 (which is even).
    # We need to set up the vector loop.
    # Start pointer for Src interior: Src + 8 (index 1)
    # Start pointer for Dst interior: Dst + 8 (index 1)
    
    # Number of elements to process in vector loop: %r10 (even)
    # We process 2 elements per iteration.
    # Loop while %r10 > 0.
    
    leaq    8(%rdx), %r8      # %r8 = Src + 8 (points to index 1)
    leaq    8(%rcx), %r9      # %r9 = Dst + 8 (points to index 1)
    
    # Loop condition: %r10 > 0
    # We can use a counter or pointer comparison.
    # Let's use %r10 as the counter, decrementing by 2 each time.
    
.L_vec_loop:
    cmpq    $0, %r10
    jle     .L_stencil_done
    
    # Process 2 elements at indices i and i+1
    # Current center pointer for element i is %r8.
    # V0 = Src[i-1 .. i]   (at %r8 - 8)
    # V1 = Src[i .. i+1]   (at %r8)
    # V2 = Src[i+1 .. i+2] (at %r8 + 8)
    
    # Note: If i=1, V0 is Src[0..1]. Valid.
    
    movups  -8(%r8), %xmm0    # V0
    movups  (%r8), %xmm1      # V1
    movups  8(%r8), %xmm2     # V2
    
    # Sum V0 + V1 + V2
    addpd   %xmm1, %xmm0
    addpd   %xmm2, %xmm0
    
    # Multiply by 1/3
    mulpd   %xmm3, %xmm0
    
    # Store to Dst[i .. i+1]
    movups  %xmm0, (%r9)
    
    # Update pointers
    addq    $16, %r8          # Src center pointer += 2 doubles
    addq    $16, %r9          # Dst center pointer += 2 doubles
    
    # Decrement count
    subq    $2, %r10
    
    jmp     .L_vec_loop

.L_stencil_done:
    ret

.L_exit:
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size   jacobi1d, .-jacobi1d
    .ident  "GCC: (Ubuntu) 10.2.0"
    .section .note.GNU-stack,"",@progbits
