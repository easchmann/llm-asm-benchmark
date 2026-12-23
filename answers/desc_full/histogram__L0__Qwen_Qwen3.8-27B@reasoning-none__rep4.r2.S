    .text
    .globl histogram
    .type histogram, @function

histogram:
    # void histogram(long n, const long *data, long nbins, long *hist)
    # arg1: n      in %rdi
    # arg2: data   in %rsi
    # arg3: nbins  in %rdx
    # arg4: hist   in %rcx

    # Save callee-saved registers we'll use
    push   %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    # Set up:
    # %r12 = n
    # %r13 = data
    # %r14 = nbins
    # %r15 = hist
    mov    %rdi, %r12
    mov    %rsi, %r13
    mov    %rdx, %r14
    mov    %rcx, %r15

    # Phase 1: Zero out hist[0..nbins-1]
    # Zero out in chunks of 4 longs (32 bytes) using AVX, then handle remainder
    # Compute nbins / 4 and nbins % 4
    mov    %r14, %rax
    mov    $4, %rcx
    div    %rcx              # rax = nbins/4, rdx = nbins%4
    mov    %rax, %r8         # r8 = number of 4-element groups

    # Zero out r8 groups of 4 (32 bytes each)
    vpxor  %ymm0, %ymm0, %ymm0
    mov    %r15, %rdi
    mov    %r8, %rcx

    .align 16
.L_zero_loop:
    test   %rcx, %rcx
    je     .L_zero_done
    vmovdqa %ymm0, (%rdi)
    add    $32, %rdi
    dec    %rcx
    jmp    .L_zero_loop
.L_zero_done:

    # Zero out the remaining elements (rdx = nbins % 4, 0 to 3 elements)
    mov    %rdx, %rcx        # rcx = number of remaining elements
.L_zero_rem:
    test   %rcx, %rcx
    je     .L_zero_all_done
    movq   $0, (%rdi)
    add    $8, %rdi
    dec    %rcx
    jmp    .L_zero_rem
.L_zero_all_done:

    # Phase 2: For each element in data[0..n-1], hist[data[i]]++
    # r12 = n, r13 = data, r15 = hist
    mov    $0, %rax          # i = 0
.L_count_loop:
    cmp    %r12, %rax
    jge    .L_done

    # Load data[i]
    mov    (%r13,%rax,8), %rbx   # rbx = data[i]

    # hist[rbx]++
    mov    (%r15,%rbx,8), %r11
    inc    %r11
    mov    %r11, (%r15,%rbx,8)

    inc    %rax
    jmp    .L_count_loop

.L_done:
    # Restore callee-saved registers
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret

    .size histogram, .-histogram
