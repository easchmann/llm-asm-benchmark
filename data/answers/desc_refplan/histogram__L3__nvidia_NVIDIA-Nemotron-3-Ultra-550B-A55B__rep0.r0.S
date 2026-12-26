.section .text
.globl histogram
.type histogram, @function

histogram:
    # Clear histogram bins: hist[0..nbins-1] = 0
    # rcx = hist base, rdx = nbins
    xor     %rax, %rax            # bin index = 0
    mov     %rdx, %r8             # r8 = nbins (loop bound)

clear_loop:
    cmp     %r8, %rax
    jge     clear_done
    movq    $0, (%rcx,%rax,8)     # hist[rax] = 0
    inc     %rax
    jmp     clear_loop

clear_done:
    # Count occurrences in data
    # rsi = data base, rdi = n, rcx = hist base
    xor     %rax, %rax            # data index = 0
    mov     %rdi, %r8             # r8 = n (loop bound)

count_loop:
    cmp     %r8, %rax
    jge     count_done
    mov     (%rsi,%rax,8), %r9    # r9 = data[rax]
    incq    (%rcx,%r9,8)          # hist[r9]++
    inc     %rax
    jmp     count_loop

count_done:
    ret

.size histogram, .-histogram
