    .text
    .globl histogram
    .type histogram, @function

histogram:
    # System V calling convention:
    #   rdi = n
    #   rsi = data (const long *)
    #   rdx = nbins
    #   rcx = hist (long *)

    # Clear hist: set every element to 0
    # hist has nbins elements, each 8 bytes
    # Loop: for b from 0 while b < nbins: hist[b] = 0

    # Save registers we need
    push    rbp
    mov     rbp, rsp

    # Clear hist loop
    # rcx = hist pointer
    # rdx = nbins (count)
    # Use a counter in rax
    mov     rax, 0
    mov     r8, rdx          # r8 = nbins for comparison
    jmp     .Lclear_cmp

.Lclear_loop:
    movq    $0, (rcx, rax, 8)

.Lclear_cmp:
    inc     rax
    cmp     rax, r8
    jl      .Lclear_loop

    # Count loop:
    # for i from 0 to n-1:
    #     r8 = data[i]
    #     hist[r8] += 1

    # rdi = n
    # rsi = data
    # rcx = hist

    mov     rax, 0           # index i
    mov     r9, rdi          # r9 = n for comparison
    jmp     .Lcount_cmp

.Lcount_loop:
    # r8 = data[i] = data + 8*i
    mov     r8, (rsi, rax, 8)
    # hist[r8] += 1
    inc     QWORD PTR (rcx, r8, 8)

.Lcount_cmp:
    inc     rax
    cmp     rax, r9
    jl      .Lcount_loop

    # Return
    pop     rbp
    ret

    .size histogram, .-histogram
