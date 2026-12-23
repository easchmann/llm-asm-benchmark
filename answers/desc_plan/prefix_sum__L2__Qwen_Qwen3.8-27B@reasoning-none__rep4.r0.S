# GNU assembler, AT&T syntax, x86-64 Linux, System V calling convention.
#
# void prefix_sum(long n, const long *a, long *out)
#
# Arguments (System V):
#   %rdi = n
#   %rsi = a
#   %rdx = out
#
# Uses AVX2 for 8-wide vector processing, with a scalar tail loop.

    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    # Arguments:
    #   %rdi = n
    #   %rsi = a (const long *)
    #   %rdx = out (long *)

    # Move n into %rcx as loop counter (number of elements processed so far)
    movq    %rdi, %rcx

    # Set up pointers
    movq    %rsi, %r8       # %r8 = pointer to current a element
    movq    %rdx, %r9       # %r9 = pointer to current out element

    # Initialize scalar carry to 0
    xorq    %rax, %rax

    # If n is 0, just return (though spec says n >= 1)
    testq   %rcx, %rcx
    jle     .Ldone

    # Main vector loop: process 8 elements at a time.
    # Continue while remaining elements >= 8.
    # We check: %rcx + 8 <= %rdi  i.e. %rcx <= %rdi - 8
    # Equivalent: while (%rdi - %rcx) >= 8

.Lvec_loop:
    # Check if we have at least 8 more elements
    # %rdi - %rcx >= 8  =>  %rcx <= %rdi - 8
    # Compute: movq %rdi, %r10; subq %rcx, %r10; cmpq $8, %r10
    # Or simpler: use a dedicated check
    # Let's use: if (%rcx + 8 > %rdi) break
    # i.e., if (%rcx > %rdi - 8) break
    # We'll do: cmpq %rcx, %rdi; but that's not directly it.
    # Let's just do: movabs $8, %r10; subq %rcx, %r10; ... no.
    # Simplest: check if n - processed >= 8
    # We have n in original %rdi. But we clobbered %rdi? No, we copied to %rcx.
    # Wait, we still have n in %rdi? No, we moved %rdi to %rcx but %rdi is still n.
    # Actually, %rdi was n, we did movq %rdi, %rcx. So %rdi still holds n.

    # Check: if (%rdi - %rcx) < 8, exit vector loop
    # Compute remaining: movq %rdi, %r10; subq %rcx, %r10; cmpq $8, %r10; jl .Lscalar_start
    # But %r10 is caller-saved, we can use it.

    movq    %rdi, %r10
    subq    %rcx, %r10
    cmpq    $8, %r10
    jl      .Lscalar_start

    # Load 8 longs from a + %rcx into %ymm0
    vmovupd (%r8), %ymm0

    # Broadcast carry from %rax to %ymm1 and add to %ymm0
    vbroadcastq %rax, %ymm1
    vaddq     %ymm1, %ymm0, %ymm0

    # Inclusive scan within the 8-element vector:
    # Step 1: v[j] += v[j-1] for j >= 1 (shift left by 1 lane = 8 bytes)
    vpslldq $8,  %ymm0, %ymm1
    vaddq   %ymm1, %ymm0, %ymm0

    # Step 2: v[j] += v[j-2] for j >= 2 (shift left by 2 lanes = 16 bytes)
    vpslldq $16, %ymm0, %ymm1
    vaddq   %ymm1, %ymm0, %ymm0

    # Step 3: v[j] += v[j-4] for j >= 4 (shift left by 4 lanes = 32 bytes)
    vpslldq $32, %ymm0, %ymm1
    vaddq   %ymm1, %ymm0, %ymm0

    # Store 8 results to out
    vmovupd %ymm0, (%r9)

    # Extract last lane (lane 7) of %ymm0 as new carry
    # vpextrq $7, %ymm0, %rax
    vpextrq $7, %ymm0, %rax

    # Update pointers and counter
    leaq    8(%r8), %r10    # a + 8
    movq    %r10, %r8
    leaq    8(%r9), %r10    # out + 8
    movq    %r10, %r9
    addq    $8, %rcx

    jmp     .Lvec_loop

.Lscalar_start:
    # Scalar tail loop: process remaining elements one by one.
    # While %rcx < %rdi (i.e., n)

.Lscalar_loop:
    cmpq    %rcx, %rdi
    jge     .Ldone

    # Load a[%rcx]
    movq    (%r8), %r10

    # Add carry
    addq    %rax, %r10

    # Store to out[%rcx]
    movq    %r10, (%r9)

    # Update carry
    movq    %r10, %rax

    # Advance
    incq    %rcx
    addq    $8, %r8
    addq    $8, %r9

    jmp     .Lscalar_loop

.Ldone:
    ret
    .size prefix_sum, .-prefix_sum
