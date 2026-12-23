    .globl sort8
    .type sort8, @function

sort8:
    # rdi = n, rsi = a
    shr     rdi, 3          # rdi = number of groups of 8

outer_loop:
    test    rdi, rdi
    je      done

    # Sort 8 elements at rsi through rsi+56
    # Insertion sort, i from 1 to 7
    mov     rcx, 1          # i

i_loop:
    cmp     rcx, 7
    ja      next_group

    # key = a[i] where i is rcx, offset = rcx*8
    lea     rax, [rsi + rcx*8]
    mov     r8, [rax]       # r8 = key

    # j = i - 1
    mov     rdx, rcx
    dec     rdx             # rdx = j

j_loop:
    test    rdx, rdx
    js      place_key       # j < 0

    # If a[j] > key (signed), shift a[j] to a[j+1], j--
    lea     r9, [rsi + rdx*8]
    mov     rax, [r9]       # a[j]
    cmp     rax, r8         # signed compare a[j] > key?
    jle     place_key

    # Shift: a[j+1] = a[j]
    # a[j+1] is at rsi + (rdx+1)*8
    lea     r10, [rsi + (rdx+1)*8]
    mov     [r10], rax

    dec     rdx
    jmp     j_loop

place_key:
    # Place key at position j+1
    # j is in rdx, so position j+1
    lea     r10, [rsi + (rdx+1)*8]
    mov     [r10], r8

    inc     rcx             # i++
    jmp     i_loop

next_group:
    add     rsi, 64         # advance to next group
    dec     rdi
    jmp     outer_loop

done:
    ret
