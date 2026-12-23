.section .text
.globl prefix_sum
.type prefix_sum, @function
.p2align 4
prefix_sum:
    # System V AMD64 calling convention:
    # %rdi = n (number of elements)
    # %rsi = a (input array, const long*)
    # %rdx = out (output array, long*)
    
    movq    %rdi, %rcx            # %rcx = n
    shrq    $1, %rcx              # %rcx = n / 2 (vector loop count, 2 elements per iter)
    xorq    %rax, %rax            # %rax = running_sum = 0

    testq   %rcx, %rcx
    jz      .Lremainder           # skip vector loop if n < 2

.Lvector_loop:
    # Load 2 elements (128 bits / 16 bytes) from a
    movdqu  (%rsi), %xmm0         # %xmm0 = [a1, a0] (a0 at lower address)

    # Inclusive prefix sum within the 2-element vector
    movdqa  %xmm0, %xmm2          # copy
    pslldq  $8, %xmm2             # %xmm2 = [a0, 0] (shift left by 8 bytes / 1 qword)
    paddq   %xmm2, %xmm0          # %xmm0 = [a1+a0, a0] = [sum_chunk, first_elem]

    # Broadcast running_sum to both lanes of %xmm1
    movq    %rax, %xmm1           # low qword = running_sum
    punpcklqdq %xmm1, %xmm1       # %xmm1 = [running_sum, running_sum]

    # Add running_sum to both elements of the scanned chunk
    paddq   %xmm1, %xmm0          # %xmm0 = [sum_chunk+running_sum, first_elem+running_sum]

    # Store results to out in correct order: out[0]=first+S, out[1]=sum+S
    # %xmm0 low qword = sum+S, high qword = first+S
    movq    %xmm0, %r8            # %r8 = sum_chunk + running_sum (low qword)
    psrldq  $8, %xmm0             # shift right by 8 bytes, low qword becomes first+S
    movq    %xmm0, %r9            # %r9 = first_elem + running_sum (was high qword)
    movq    %r9, (%rdx)           # out[0] = first_elem + running_sum
    movq    %r8, 8(%rdx)          # out[1] = sum_chunk + running_sum

    # Update running_sum for next iteration
    movq    %r8, %rax             # running_sum = sum_chunk + running_sum

    # Advance pointers
    addq    $16, %rsi             # a += 2 * sizeof(long)
    addq    $16, %rdx             # out += 2 * sizeof(long)
    decq    %rcx
    jnz     .Lvector_loop

.Lremainder:
    # Handle last element if n is odd
    testq   $1, %rdi
    jz      .Ldone

    movq    (%rsi), %r8           # load last element
    addq    %r8, %rax             # running_sum += element
    movq    %rax, (%rdx)          # store final prefix sum

.Ldone:
    ret

.size prefix_sum, .-prefix_sum
