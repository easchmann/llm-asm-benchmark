    .globl popcount
    .text
    .type popcount, @function
popcount:
    # Argument 1: rdi = long n
    # Argument 2: rsi = const unsigned long *a
    # Argument 3: rdx = long *counts
    
    test    %rdi, %rdi
    jle     .Ldone

.Lmain_loop:
    movq    (%rsi), %rax        # rax = v = a[i]
    xorq    %rcx, %rcx          # rcx = c = 0

    # Kernighan algorithm: while (v) { v &= v - 1; c++; }
.Lwhile:
    test    %rax, %rax
    jz      .Lend_while
    
    leaq    -1(%rax), %r8       # r8 = v - 1
    andq    %r8, %rax           # v = v & (v - 1)
    incq    %rcx                # c++
    jmp     .Lwhile

.Lend_while:
    movq    %rcx, (%rdx)        # counts[i] = c

    addq    $8, %rsi            # Advance input pointer
    addq    $8, %rdx            # Advance output pointer
    decq    %rdi                # Decrement n
    jnz     .Lmain_loop

.Ldone:
    ret
