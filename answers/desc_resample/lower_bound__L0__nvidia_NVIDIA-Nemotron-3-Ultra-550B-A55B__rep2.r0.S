.section .text
.globl lower_bound
.type lower_bound, @function
lower_bound:
    push %r12                    # Save callee-saved register used for key
    xor %r9, %r9                 # t = 0 (outer loop index)

.Louter_loop:
    cmp %r9, %rdx                # Compare t with q
    jge .Lend                    # If t >= q, exit

    mov (%rcx, %r9, 8), %r12     # Load key = keys[t]
    xor %r10, %r10               # lo = 0
    mov %rdi, %r11               # hi = n

.Lbinary_search:
    cmp %r10, %r11               # Compare lo and hi
    jge .Lstore                  # If lo >= hi, binary search done

    mov %r11, %rax               # rax = hi
    sub %r10, %rax               # rax = hi - lo
    shr $1, %rax                 # rax = (hi - lo) / 2
    add %r10, %rax               # rax = mid = lo + (hi - lo)/2

    cmp (%rsi, %rax, 8), %r12    # Compare sorted[mid] with key
    jl .Lless                    # If sorted[mid] < key, go to less

    # sorted[mid] >= key: hi = mid
    mov %rax, %r11
    jmp .Lbinary_search

.Lless:
    # sorted[mid] < key: lo = mid + 1
    lea 1(%rax), %r10
    jmp .Lbinary_search

.Lstore:
    mov %r10, (%r8, %r9, 8)      # Store idx[t] = lo
    inc %r9                      # t++
    jmp .Louter_loop

.Lend:
    pop %r12                     # Restore callee-saved register
    ret

.size lower_bound, .-lower_bound
