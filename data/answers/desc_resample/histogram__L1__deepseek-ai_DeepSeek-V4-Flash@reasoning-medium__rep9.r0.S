.text
.globl histogram
.type histogram, @function

histogram:
    # Save arguments in caller-saved registers (no callee-saved used)
    mov %rdi, %r8    # n
    mov %rsi, %r9    # data
    mov %rdx, %r10   # nbins
    mov %rcx, %r11   # hist

    # Set all elements of hist to 0 using rep stosq
    mov %r11, %rdi   # destination
    mov %r10, %rcx   # number of qwords = nbins
    xor %eax, %eax   # zero value
    rep stosq         # while (rcx--) *rdi++ = rax;

    # Counting loop
    xor %eax, %eax   # i = 0
.Lloop:
    cmp %r8, %rax    # if (i >= n) break
    jge .Ldone
    movq (%r9,%rax,8), %rdx   # load data[i]
    addq $1, (%r11,%rdx,8)    # hist[data[i]]++
    inc %rax
    jmp .Lloop
.Ldone:
    ret
.size histogram, .-histogram
