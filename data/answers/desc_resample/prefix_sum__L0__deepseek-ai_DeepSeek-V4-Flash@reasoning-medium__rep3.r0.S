/* prefix_sum: compute cumulative sum of an array.
   void prefix_sum(long n, const long *a, long *out)
   Using SSE2 to process two elements at a time.
*/
    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    # rdi = n, rsi = a, rdx = out
    xor %eax, %eax              # carry = 0

    # Process pairs while n >= 2
    jmp .Lcheck_pair

.Lloop_pair:
    movdqu (%rsi), %xmm0        # xmm0 = [a[i], a[i+1]]
    movdqa %xmm0, %xmm1
    pslldq $8, %xmm1            # xmm1 = [0, a[i]]
    paddq %xmm1, %xmm0          # xmm0 = [a[i], a[i]+a[i+1]]

    # add carry to both elements
    movq %rax, %xmm2            # xmm2 = [carry, 0]
    punpcklqdq %xmm2, %xmm2     # xmm2 = [carry, carry]
    paddq %xmm2, %xmm0          # xmm0 = [carry+a[i], carry+a[i]+a[i+1]]

    movdqu %xmm0, (%rdx)        # store two outputs

    # extract new carry = element 1 (high part of xmm0)
    pshufd $0x4E, %xmm0, %xmm0  # swap the two 64-bit halves
    movq %xmm0, %rax            # carry = old high element

    # advance pointers and decrease count
    add $16, %rsi
    add $16, %rdx
    sub $2, %rdi

.Lcheck_pair:
    cmp $2, %rdi
    jae .Lloop_pair

    # Handle possible single leftover element
    test %rdi, %rdi
    jz .Ldone

    # scalar tail: one element
    movq (%rsi), %rcx
    addq %rcx, %rax
    movq %rax, (%rdx)

.Ldone:
    ret
    .size prefix_sum, .-prefix_sum
