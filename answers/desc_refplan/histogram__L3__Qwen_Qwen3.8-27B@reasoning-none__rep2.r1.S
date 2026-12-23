/* x86-64 Linux, System V calling convention
 * void histogram(long n, const long *data, long nbins, long *hist)
 *   n    in rdi
 *   data in rsi
 *   nbins in rdx
 *   hist in rcx
 */

    .text
    .globl histogram
    .type histogram, @function

histogram:
    # Clear hist[0..nbins-1] to zero
    # rdx = nbins
    # rcx = hist
    # rax = loop index (number of bins processed so far)
    xorl %eax, %eax          # rax = 0
    testq %rdx, %rdx
    je 1f                    # skip if nbins == 0 (though nbins >= 1 per spec)
.Lclear_loop:
    movq $0, 8*(%rcx, %rax, 8)
    incq %rax
    cmpq %rdx, %rax
    jne .Lclear_loop
1:
    # Count occurrences
    # rdi = n
    # rsi = data
    # rcx = hist
    # rax = loop index
    xorl %eax, %eax          # rax = 0
    testq %rdi, %rdi
    je .Ldone                # skip if n == 0 (though n >= 1 per spec)
.Lcount_loop:
    movq (%rsi, %rax, 8), %r8   # r8 = data[i]
    incq 8*(%rcx, %r8, 8)       # hist[data[i]]++
    incq %rax
    cmpq %rdi, %rax
    jne .Lcount_loop
.Ldone:
    ret

    .size histogram, .-histogram
    .section .note.GNU-stack, "", @progbits
