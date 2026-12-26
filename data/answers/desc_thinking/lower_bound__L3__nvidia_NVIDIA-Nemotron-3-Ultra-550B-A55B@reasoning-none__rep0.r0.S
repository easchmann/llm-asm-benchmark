.section .text
.globl lower_bound
.type lower_bound, @function
.align 16

lower_bound:
    /* Arguments (System V AMD64 ABI):
     *   rdi = n       (size_t/long, number of elements in sorted)
     *   rsi = sorted  (const long *)
     *   rdx = q       (size_t/long, number of elements in keys/idx)
     *   rcx = keys    (const long *)
     *   r8  = idx     (long *)
     */
    
    test    %rdx, %rdx
    jz      .Ldone                    // q == 0, nothing to do

    xor     %rax, %rax                // loop counter i = 0

.Louter_loop:
    cmp     %rdx, %rax
    jae     .Ldone                    // if (i >= q) break

    /* Load key = keys[i] */
    mov     (%rcx,%rax,8), %r9        // r9 = key
    mov     %rdi, %r10                // r10 = n (will be modified in binary search)

    /* Binary search for first element >= key in sorted[0..n-1] */
    test    %r10, %r10
    jz      .Lstore_n                 // if n == 0, result is 0 (but n>=1 per spec)

    xor     %r11, %r11                // r11 = low = 0
    mov     %r10, %r12                // r12 = high = n

.Lbinary_search:
    cmp     %r11, %r12
    jae     .Lstore_result            // if (low >= high) break

    /* mid = low + (high - low) / 2 */
    mov     %r11, %r13
    add     %r12, %r13
    shr     %r13                      // r13 = mid

    /* Load sorted[mid] */
    mov     (%rsi,%r13,8), %r14       // r14 = sorted[mid]

    /* Compare sorted[mid] with key */
    cmp     %r14, %r9
    jg      .Lmove_high               // if (key > sorted[mid]) low = mid + 1
                                      // else high = mid

    /* key <= sorted[mid] -> high = mid */
    mov     %r13, %r12
    jmp     .Lbinary_search

.Lmove_high:
    /* key > sorted[mid] -> low = mid + 1 */
    lea     1(%r13), %r11
    jmp     .Lbinary_search

.Lstore_result:
    /* r12 = low = first index where sorted[low] >= key, or n if none */
    mov     %r12, (%r8,%rax,8)        // idx[i] = low
    jmp     .Lnext_iter

.Lstore_n:
    /* n == 0 case (not needed per spec n>=1, but kept for correctness) */
    mov     %r10, (%r8,%rax,8)        // idx[i] = 0

.Lnext_iter:
    inc     %rax
    jmp     .Louter_loop

.Ldone:
    ret

.size lower_bound, .-lower_bound
