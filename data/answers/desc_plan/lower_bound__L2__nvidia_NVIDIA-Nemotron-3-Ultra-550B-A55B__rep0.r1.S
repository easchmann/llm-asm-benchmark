.section .text
.globl lower_bound
.type lower_bound, @function

lower_bound:
    # System V AMD64 ABI register assignment:
    #   RDI = n (long)
    #   RSI = sorted (const long*)
    #   RDX = q (long)
    #   RCX = keys (const long*)
    #   R8  = idx (long*)

    # Move arguments to convenient caller‑saved registers
    movq    %rcx, %r9        # R9 = keys pointer
    movq    %r8,  %r10       # R10 = idx pointer
    movq    %rdx, %rcx       # RCX = q (loop counter)

    testq   %rcx, %rcx
    jz      .Ldone

.Lloop_keys:
    # Load current key
    movq    (%r9), %r11      # R11 = key

    # Binary search on sorted[0..n-1]
    xorq    %rax, %rax       # lo = 0
    movq    %rdi, %rdx       # hi = n

.Lbinary_search:
    cmpq    %rax, %rdx
    jle     .Lfound          # exit when lo >= hi

    movq    %rax, %r8
    addq    %rdx, %r8
    shrq    $1, %r8          # mid = (lo + hi) / 2

    cmpq    %r11, (%rsi,%r8,8)
    jg      .Lkey_greater    # key > sorted[mid] -> search right half

    # key <= sorted[mid] -> hi = mid
    movq    %r8, %rdx
    jmp     .Lbinary_search

.Lkey_greater:
    # key > sorted[mid] -> lo = mid + 1
    leaq    1(%r8), %rax
    jmp     .Lbinary_search

.Lfound:
    # Store result (lo == hi)
    movq    %rax, (%r10)

    # Advance to next key / output slot
    addq    $8, %r9
    addq    $8, %r10
    decq    %rcx
    jnz     .Lloop_keys

.Ldone:
    ret

.size lower_bound, .-lower_bound
