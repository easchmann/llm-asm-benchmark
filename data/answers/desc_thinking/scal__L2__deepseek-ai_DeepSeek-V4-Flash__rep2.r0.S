.globl scal
.text

# void scal(long n, double a, double *x)
# rdi = n, xmm0 = a, rsi = x
scal:
    # Broadcast scalar a into both lanes of ymm1
    vbroadcastsd %xmm0, %ymm1
    
    # Use AVX2 to process 4 doubles at a time
    movq    %rdi, %rax
    shrq    $2, %rax              # Number of 4-element chunks
    je      .Lscalar_tail         # If fewer than 4 elements, go scalar
    
    # Main loop over 4-element chunks
    xorl    %ecx, %ecx
.Lloop4:
    vmovupd (%rsi,%rcx,8), %ymm0  # Load 4 doubles
    vmulpd  %ymm1, %ymm0, %ymm0   # Multiply by scalar a
    vmovupd %ymm0, (%rsi,%rcx,8)  # Store result back
    addq    $4, %rcx              # Advance by 4 elements
    decq    %rax
    jne     .Lloop4
    
    # Handle remaining elements (0-3)
    movq    %rdi, %rax
    andq    $3, %rax              # n % 4
    je      .Ldone
    
.Lscalar_tail:
    # Scalar loop for remaining elements (may also handle all if n < 4)
    movq    %rdi, %rax            # total count
    subq    %rcx, %rax            # remaining = n - processed
    je      .Ldone                # nothing left
    
    # Process remaining elements one at a time
.Lloop1:
    movsd   (%rsi,%rcx,8), %xmm2  # Load one double
    mulsd   %xmm0, %xmm2          # Multiply by scalar a (xmm0 still holds a)
    movsd   %xmm2, (%rsi,%rcx,8)  # Store result
    incq    %rcx                  # Advance by 1 element
    decq    %rax
    jne     .Lloop1
    
.Ldone:
    vzeroupper                     # Clean up AVX state
    ret
