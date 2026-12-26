.section .text
.globl lower_bound
.type lower_bound, @function
.align 16

lower_bound:
    /* Arguments (System V AMD64 ABI):
     *   rdi = n       (long, number of elements in sorted)
     *   rsi = sorted  (const long *)
     *   rdx = q       (long, number of elements in keys/idx)
     *   rcx = keys    (const long *)
     *   r8  = idx     (long *)
     */
    
    test    %rdx, %rdx
    jz      .Ldone                    // q == 0, nothing to do

    push    %rbx                      // save callee-saved registers
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    xor     %rax, %rax                // loop counter i = 0

.Louter_loop:
    cmp     %rdx, %rax
    jae     .Ldone                    // if (i >= q) break

    /* Load key = keys[i] */
    mov     (%rcx,%rax,8), %r9        // r9 = key
    mov     %rdi, %r10                // r10 = n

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

    /* Compare sorted[mid] with key: find first element NOT SMALLER than key (>=) */
    cmp     %r9, %r14                 // Compare sorted[mid] with key
    jge     .Lmove_high               // if (sorted[mid] >= key) high = mid
                                      // else low = mid + 1

    /* key > sorted[mid] -> low = mid + 1 */
    lea     1(%r13), %r11
    jmp     .Lbinary_search

.Lmove_high:
    /* sorted[mid] >= key -> high = mid */
    mov     %r13, %r12
    jmp     .Lbinary_search

.Lstore_result:
    /* r12 = low = first index where sorted[low] >= key, or n if none */
    mov     %r12, (%r8,%rax,8)        // idx[i] = low

.Lnext_iter:
    inc     %rax
    jmp     .Louter_loop

.Ldone:
    pop     %r15                      // restore callee-saved registers
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

.size lower_bound, .-lower_bound
