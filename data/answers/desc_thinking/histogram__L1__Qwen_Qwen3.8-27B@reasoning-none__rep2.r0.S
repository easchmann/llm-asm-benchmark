    .text
    .globl histogram
    .type histogram, @function

histogram:
    # void histogram(long n, const long *data, long nbins, long *hist)
    # rdi = n
    # rsi = data
    # rdx = nbins
    # rcx = hist

    # Save callee-saved registers we'll use
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r8
    pushq   %r9

    # Load arguments into callee-saved registers for convenience
    movq    %rdi, %r12      # r12 = n
    movq    %rsi, %r13      # r13 = data
    movq    %rdx, %r14      # r14 = nbins
    movq    %rcx, %r15      # r15 = hist

    # First, zero out hist array: nbins elements, each 8 bytes
    # Use vector stores to zero memory
    # nbins is in r14, each element is 8 bytes, so total bytes = nbins * 8

    # We'll zero using 32-byte (ymm) stores
    # nbins elements * 8 bytes = nbins*8 bytes
    # Number of 32-byte chunks = nbins*8 / 32 = nbins / 4

    # But nbins may not be a multiple of 4, so handle the remainder
    # Let's just use a simple loop with scalar or vector stores

    # Actually, let's use a simpler approach: memset-style with vpxor and stores
    # But we need to be careful about alignment. Let's use scalar stores for simplicity
    # since correctness is more important than speed here, but we can use vector for bulk.

    # Let me think about a clean approach:
    # 1. Zero hist: loop nbins times, store 0 to hist[i]
    # 2. Count: loop n times, load data[i], then atomic-ish increment hist[data[i]]

    # For zeroing, we can use 32-byte stores if aligned, or just scalar.
    # Since we don't know alignment, let's use scalar for the zeroing to be safe,
    # or use aligned vector if we can assume 32-byte alignment (which is common).
    # Actually, the problem doesn't guarantee alignment, so let's be safe.

    # Zero out hist array
    # We'll zero in chunks of 8 elements (64 bytes) using ymm, but need alignment.
    # Let's just do a simple scalar loop for zeroing to keep it simple and correct.
    # Actually, let's use a better approach: zero with 32-byte stores, handling the tail.

    # Simpler: just zero element by element. It's O(nbins) which is fine.
    xorl    %eax, %eax
    xorl    %ebx, %ebx          # ebx = 0
    leaq    0(,%rbx,8), %r8     # r8 = 0 (byte offset)
    movq    $0, %rdi            # temp for zero value

zero_loop:
    cmpq    %r14, %rbx
    je      count_loop
    movq    $0, (%r15,%rbx,8)
    incq    %rbx
    jmp     zero_loop

    # Now count: for each i from 0 to n-1, hist[data[i]] += 1
count_loop:
    cmpq    %r12, %rbx          # compare i (rbx) with n (r12)
    je      done

    # Load data[i]
    movq    (%r13,%rbx,8), %rax   # rax = data[i], which is a bin index (0 to nbins-1)

    # Now we need to increment hist[data[i]]
    # hist is at r15, element size is 8 bytes
    # So we want to do: hist[rax] += 1
    # Address: r15 + rax*8
    movq    (%r15,%rax,8), %rdx
    addq    $1, %rdx
    movq    %rdx, (%r15,%rax,8)

    incq    %rbx
    jmp     count_loop

done:
    # Restore registers
    popq    %r9
    popq    %r8
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx

    ret

    .size histogram, .-histogram
