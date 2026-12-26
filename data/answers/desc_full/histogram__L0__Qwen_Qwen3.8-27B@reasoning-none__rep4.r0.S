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
    # hist is an array of nbins 8-byte elements
    # We want to memset hist to 0 for nbins*8 bytes
    # Use a loop; for simplicity, just do it element by element or use rep stosq.
    # Let's use rep stosq.
    # Save RDI and RDI is going to be changed, so we need to be careful.
    # Actually, let's just do a simple loop or use movups.
    # Since nbins can be anything, let's do a loop with AVX to zero out.
    # Each AVX zero is 32 bytes = 4 longs.
    # But alignment might be an issue. Let's just do it safely.
    # Actually, the simplest: use a loop to zero out nbins elements.
    # Or use memset-like approach.

    # Let's zero out hist using a loop.
    # We'll zero out as many 32-byte chunks as possible, then handle the rest.
    mov    %r15, %rdi        # destination for zeroing
    mov    %r14, %rcx        # count = nbins (number of elements)

    # We'll zero out in chunks of 4 longs (32 bytes) using xmm/ymm
    # But first, handle alignment. Actually, since we don't know alignment,
    # let's just do it element by element for simplicity, or use a more careful approach.

    # Let's use a simple approach: zero out using a loop with 4-element chunks via AVX.
    # Compute how many 4-element groups:
    mov    %r14, %rax
    mov    $3, %rcx
    shr    %rax, %rcx        # rax = nbins >> 3? No, we want nbins/4
    # Let me redo: groups = nbins / 4
    mov    %r14, %rax
    mov    $4, %rcx
    div    %rcx              # rax = nbins/4, rdx = nbins%4
    mov    %rax, %r8         # r8 = number of 4-element groups

    # Zero out r8 groups of 4 (32 bytes each)
    # r15 points to hist
    # Use vpxor to zero a ymm register
    vpxor  %ymm0, %ymm0, %ymm0
    mov    %r15, %rdi
    mov    %r8, %rcx
    .align 16
zero_loop:
    test   %rcx, %rcx
    je     .L_zero_done
    vmovdqa %ymm0, (%rdi)
    add    $32, %rdi
    dec    %rcx
    jmp    zero_loop
.L_zero_done:

    # Now zero out the remaining rdx elements (0 to 3)
    # rdx has the remainder from the div above
    mov    %r14, %rax
    mov    $4, %rcx
    div    %rcx              # rdx = nbins % 4
    mov    %rdx, %rcx        # rcx = number of remaining elements
    # rdi currently points past the zeroed groups
    # Zero out rcx elements (each 8 bytes)
    # We can just do it one by one or use a smaller vector
zero_rem_loop:
    test   %rcx, %rcx
    je     .L_zero_all_done
    movq   $0, (%rdi)
    add    $8, %rdi
    dec    %rcx
    jmp    zero_rem_loop
.L_zero_all_done:

    # Phase 2: For each element in data[0..n-1], hist[data[i]]++
    # r12 = n, r13 = data, r15 = hist
    mov    %r12, %rcx        # loop counter = n
    test   %rcx, %rcx
    je     .L_done

.L_loop:
    # Load data[i]
    # i is tracked by rcx (decrementing) or we can use a forward counter
    # Let's use rcx as the index, going from 0 to n-1
    # Actually, let me restructure: use rax as index
    # Reset: use a forward loop
    mov    $0, %rax          # i = 0

.L_loop2:
    cmp    %r12, %rax
    jge    .L_done
    # Load data[i]
    mov    (%r13,%rax,8), %rbx   # rbx = data[i]
    # hist[rbx]++
    # hist + rbx*8
    mov    (%r15,%rbx,8), %r11
    add    $1, %r11
    mov    %r11, (%r15,%rbx,8)
    inc    %rax
    jmp    .L_loop2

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
