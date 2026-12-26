.section .text
.globl lower_bound
.type lower_bound, @function
lower_bound:
    # rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
    mov     r9, rdx            # q (counter)
    mov     r10, rcx           # keys pointer
    mov     r11, r8            # idx pointer
    test    r9, r9
    jz      .Lreturn

.Louter:
    mov     rax, [r10]         # load current key
    xor     rcx, rcx           # low = 0
    mov     rdx, rdi           # high = n

.Linner:
    cmp     rcx, rdx
    jge     .Lfound            # if low >= high, done

    # mid = low + (high - low) / 2  (avoids overflow)
    mov     r8, rdx
    sub     r8, rcx
    shr     r8, 1
    add     r8, rcx

    cmp     qword ptr [rsi + r8*8], rax   # sorted[mid] < key ?
    jl      .Lless

    # sorted[mid] >= key
    mov     rdx, r8            # high = mid
    jmp     .Linner

.Lless:
    # sorted[mid] < key
    lea     rcx, [r8 + 1]      # low = mid + 1
    jmp     .Linner

.Lfound:
    mov     [r11], rcx         # store result
    add     r10, 8             # advance keys
    add     r11, 8             # advance idx
    dec     r9
    jnz     .Louter

.Lreturn:
    ret

.size lower_bound, .-lower_bound

.section .note.GNU-stack,"",@progbits
