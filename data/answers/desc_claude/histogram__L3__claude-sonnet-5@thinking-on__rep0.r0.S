.globl histogram
.text
histogram:
    # Incoming (SysV):
    # rdi = n
    # rsi = data
    # rdx = nbins
    # rcx = hist

    mov %rdi, %r10      # r10 = n
    mov %rsi, %r11      # r11 = data pointer
    mov %rdx, %r9       # r9  = nbins
    mov %rcx, %r8       # r8  = hist pointer

    # Zero out hist[0..nbins-1]
    xor %eax, %eax
    mov %r8, %rdi
    mov %r9, %rcx
    rep stosq

    # Loop over data[i], increment hist[data[i]]
    xor %rax, %rax       # i = 0
.loop:
    cmp %r10, %rax
    jge .done
    mov (%r11,%rax,8), %rdx    # value = data[i]
    incq (%r8,%rdx,8)          # hist[value]++
    inc %rax
    jmp .loop
.done:
    ret
