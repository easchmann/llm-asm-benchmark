    .text
    .globl histogram
    .type histogram, @function

histogram:
    # System V calling convention:
    # rdi = n
    # rsi = data
    # rdx = nbins
    # rcx = hist

    # Copy parameters to callee-saved / convenient registers
    mov     r12, rdi        # r12 = n
    mov     r13, rsi        # r13 = data
    mov     r14, rdx        # r14 = nbins
    mov     r15, rcx        # r15 = hist

    # Step 1: Clear hist[0..nbins-1]
    xor     rax, rax        # rax = index
.clear_loop:
    cmp     rax, r14        # compare index with nbins
    jge     .clear_done     # if index >= nbins, done
    movq    (r15, rax, 8), $0  # hist[index] = 0
    inc     rax
    jmp     .clear_loop
.clear_done:

    # Step 2: Count loop
    # for i from 0 to n-1: hist[data[i]]++
    xor     rax, rax        # rax = i
.count_loop:
    cmp     rax, r12        # i < n?
    jge     .done
    mov     rbx, (r13, rax, 8)   # rbx = data[i]
    incq    (r15, rbx, 8)        # hist[data[i]]++
    inc     rax
    jmp     .count_loop
.done:
    ret

    .size histogram, .-histogram
