.section .text
.globl lower_bound
.type lower_bound, @function
lower_bound:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Move arguments to callee-saved registers
    movq    %rdi, %r13          # n
    movq    %rsi, %rbx          # sorted
    movq    %rdx, %r14          # q
    movq    %rcx, %rbp          # keys
    movq    %r8,  %r12          # idx

    # Compute number of pairs (q / 2)
    movq    %r14, %rax
    shrq    $1, %rax
    movq    %rax, %r15          # pair loop counter
    testq   %r15, %r15
    jz      1f                  # skip pair loop if q < 2

2:  # pair_loop: process 2 keys at a time
    movq    (%rbp), %rdx        # key0
    movq    8(%rbp), %rcx       # key1
    xorq    %r8, %r8            # low0 = 0
    xorq    %r10, %r10          # low1 = 0
    movq    %r13, %r9           # high0 = n
    movq    %r13, %r11          # high1 = n

3:  # binary_search_loop for both keys
    # Check if key0 is done
    cmpq    %r8, %r9
    jle     4f                  # if low0 >= high0, key0 done

    # Check if key1 is done
    cmpq    %r10, %r11
    jle     5f                  # if low1 >= high1, key1 done

    # Both keys active
    # key0: mid0 = low0 + (high0 - low0) / 2
    movq    %r9, %rdi
    subq    %r8, %rdi
    shrq    $1, %rdi
    addq    %r8, %rdi           # mid0 in rdi
    movq    (%rbx, %rdi, 8), %rax   # sorted[mid0]
    cmpq    %rax, %rdx          # compare key0 with sorted[mid0]
    jle     6f                  # if key0 <= sorted[mid0]
    leaq    1(%rdi), %r8        # low0 = mid0 + 1
    jmp     7f
6:
    movq    %rdi, %r9           # high0 = mid0
7:
    # key1: mid1 = low1 + (high1 - low1) / 2
    movq    %r11, %rsi
    subq    %r10, %rsi
    shrq    $1, %rsi
    addq    %r10, %rsi          # mid1 in rsi
    movq    (%rbx, %rsi, 8), %rax   # sorted[mid1]
    cmpq    %rax, %rcx          # compare key1 with sorted[mid1]
    jle     8f                  # if key1 <= sorted[mid1]
    leaq    1(%rsi), %r10       # low1 = mid1 + 1
    jmp     3b
8:
    movq    %rsi, %r11          # high1 = mid1
    jmp     3b

4:  # key0 done, only key1 active
    cmpq    %r10, %r11
    jle     9f                  # both done
    movq    %r11, %rsi
    subq    %r10, %rsi
    shrq    $1, %rsi
    addq    %r10, %rsi          # mid1
    movq    (%rbx, %rsi, 8), %rax
    cmpq    %rax, %rcx
    jle     10f
    leaq    1(%rsi), %r10
    jmp     4b
10:
    movq    %rsi, %r11
    jmp     4b

5:  # key1 done, only key0 active
    cmpq    %r8, %r9
    jle     9f                  # both done
    movq    %r9, %rdi
    subq    %r8, %rdi
    shrq    $1, %rdi
    addq    %r8, %rdi           # mid0
    movq    (%rbx, %rdi, 8), %rax
    cmpq    %rax, %rdx
    jle     11f
    leaq    1(%rdi), %r8
    jmp     5b
11:
    movq    %rdi, %r9
    jmp     5b

9:  # both keys done, store results
    movq    %r8, (%r12)         # idx0
    movq    %r10, 8(%r12)       # idx1
    addq    $16, %rbp           # advance keys pointer by 2
    addq    $16, %r12           # advance idx pointer by 2
    decq    %r15
    jnz     2b

1:  # remainder loop: handle q % 2
    testq   $1, %r14
    jz      5f

    # scalar binary search for the last key
    movq    (%rbp), %rax        # key
    xorq    %rdx, %rdx          # low = 0
    movq    %r13, %rsi          # high = n

6:  # scalar_binary_search_loop
    cmpq    %rdx, %rsi
    jle     7f                  # if low >= high, done
    movq    %rsi, %rdi
    subq    %rdx, %rdi
    shrq    $1, %rdi
    addq    %rdx, %rdi          # mid = low + (high - low)/2
    movq    (%rbx, %rdi, 8), %r8   # sorted[mid]
    cmpq    %r8, %rax
    jle     8f                  # if key <= sorted[mid]
    leaq    1(%rdi), %rdx       # low = mid + 1
    jmp     6b
8:
    movq    %rdi, %rsi          # high = mid
    jmp     6b

7:
    movq    %rdx, (%r12)        # store result

5:  # done
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    retq

.size lower_bound, .-lower_bound
