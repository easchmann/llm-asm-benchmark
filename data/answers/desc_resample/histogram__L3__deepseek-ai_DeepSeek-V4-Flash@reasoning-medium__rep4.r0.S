    .text
    .globl histogram
    .type histogram, @function
histogram:
    # Save original arguments in caller-saved registers
    movq %rcx, %r8      # hist pointer
    movq %rsi, %r9      # data pointer
    movq %rdi, %r10     # n

    # Zero out the hist array (for i=0; i<nbins; i++) hist[i] = 0
    movq $0, %rax       # value to store (0)
    movq %rdx, %rcx     # nbins (count for rep stosq)
    movq %r8, %rdi      # destination pointer (hist)
    cld
    rep stosq

    # Count occurrences: for each i in [0,n), hist[data[i]]++
    xorq %rcx, %rcx     # i = 0
.Lloop:
    cmpq %r10, %rcx     # i >= n?
    jge .Ldone
    movq (%r9,%rcx,8), %rdx   # value = data[i]
    incq (%r8,%rdx,8)         # hist[value]++
    incq %rcx                 # i++
    jmp .Lloop
.Ldone:
    ret
    .size histogram, .-histogram
