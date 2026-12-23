.section .text
.globl lower_bound
.type lower_bound, @function
lower_bound:
    /* System V AMD64 ABI:
     *   RDI = n (long)
     *   RSI = sorted (const long*)
     *   RDX = q (long)
     *   RCX = keys (const long*)
     *   R8  = idx (long*)
     */
    testq   %rdx, %rdx
    jle     .Ldone                  // q <= 0 (should not happen per spec)

.Lloop_keys:
    movq    (%rcx), %rax            // load current key
    xorq    %r9, %r9                // low = 0
    movq    %rdi, %r10              // high = n

.Lbin_loop_cond:
    cmpq    %r10, %r9
    jae     .Lbin_done              // if low >= high, binary search done

    // mid = (low + high) >> 1 (unsigned)
    movq    %r9, %r11
    addq    %r10, %r11
    shrq    $1, %r11

    // compare sorted[mid] with key (signed comparison)
    cmpq    (%rsi,%r11,8), %rax
    jl      .Lless                  // if sorted[mid] < key

    // else sorted[mid] >= key: high = mid
    movq    %r11, %r10
    jmp     .Lbin_loop_cond

.Lless:
    // low = mid + 1
    leaq    1(%r11), %r9
    jmp     .Lbin_loop_cond

.Lbin_done:
    movq    %r9, (%r8)              // store result

    addq    $8, %rcx                // advance keys pointer
    addq    $8, %r8                 // advance idx pointer
    decq    %rdx
    jnz     .Lloop_keys

.Ldone:
    ret

.size lower_bound, .-lower_bound
