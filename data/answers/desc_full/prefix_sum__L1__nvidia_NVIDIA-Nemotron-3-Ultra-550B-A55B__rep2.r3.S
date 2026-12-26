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
    # %xmm0 = [a[i+1], a[i]] (lane 1 = high qword, lane 0 = low qword)
    movdqu  (%rsi), %xmm0         

    # Inclusive prefix sum within the 2-element vector
    # %xmm0 becomes [a[i], a[i]+a[i+1]]
    movdqa  %xmm0, %xmm2          # copy
    pslldq  $8, %xmm2             # %xmm2 = [a[i], 0] (shift left by 8 bytes / 1 qword)
    paddq   %xmm2, %xmm0          # %xmm0 = [a[i], a[i]+a[i+1]]

    # Broadcast running_sum to both lanes of %xmm1
    movq    %rax, %xmm1           # low qword = running_sum
    punpcklqdq %xmm1, %xmm1       # %xmm1 = [running_sum, running_sum]

    # Add running_sum to both elements of the scanned chunk
    # %xmm0 = [a[i]+S, a[i]+a[i+1]+S] = [out[i], out[i+1]]
    paddq   %xmm1, %xmm0          

    # Store results to out
    movdqu  %xmm0, (%rdx)         # store both out[i] and out[i+1]

    # Update running_sum for next iteration (last element of chunk = high qword)
    psrldq  $8, %xmm0             # shift right by 8 bytes, low qword becomes out[i+1]
    movq    %xmm0, %rax           # running_sum = out[i+1]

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
