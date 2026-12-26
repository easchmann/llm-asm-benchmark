    .text
    .globl histogram
    .type histogram, @function

# void histogram(long n, const long *data, long nbins, long *hist)
# Arguments:
#   rdi = n
#   rsi = data
#   rdx = nbins
#   rcx = hist

histogram:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    mov     %rsp, %rbp

    # Preserve original arguments
    mov     %rdi, %r12          # r12 = n
    mov     %rsi, %r13          # r13 = data
    mov     %rdx, %r14          # r14 = nbins
    mov     %rcx, %r15          # r15 = hist

    # Initialize hist[0..nbins-1] to zero
    xor     %eax, %eax
    mov     %r15, %rdi          # rdi = hist
    mov     %r14, %rsi          # rsi = nbins
    test    %rsi, %rsi
    jle     .init_done

.Linit_loop:
    movq    $0, (%rdi)
    add     $8, %rdi
    dec     %rsi
    jnz     .Linit_loop

.init_done:
    # Now count
    xor     %ebx, %ebx          # i = 0
.Lcount_loop:
    cmp     %r12, %rbx          # i < n?
    jge     .done

    mov     (%r13,%rbx,8), %rcx # value = data[i]
    incq    (%r15,%rcx,8)       # hist[value]++
    inc     %rbx
    jmp     .Lcount_loop

.done:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size histogram, .-histogram
