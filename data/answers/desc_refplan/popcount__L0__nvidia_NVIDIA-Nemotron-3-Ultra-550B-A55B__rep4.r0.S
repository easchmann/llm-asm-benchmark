.text
.globl popcount
.type popcount, @function
popcount:
    /* Load SWAR constants into caller‑saved registers */
    movabs $0x5555555555555555, %r8      # m1  = 0x5555...
    movabs $0x3333333333333333, %r9      # m2  = 0x3333...
    movabs $0x0F0F0F0F0F0F0F0F, %r10     # m4  = 0x0F0F...
    movabs $0x0101010101010101, %r11     # h01 = 0x0101...

    /* n is in %rdi; if zero, nothing to do (though n >= 1 per spec) */
    test %rdi, %rdi
    jz .Lend

.Lloop:
    /* Load v = a[i] */
    mov (%rsi), %rax

    /* Step 1: v = v - ((v >> 1) & m1) */
    mov %rax, %rcx
    shr %rcx
    and %r8, %rcx
    sub %rcx, %rax

    /* Step 2: v = (v & m2) + ((v >> 2) & m2) */
    mov %rax, %rcx
    shr $2, %rcx
    and %r9, %rax
    and %r9, %rcx
    add %rcx, %rax

    /* Step 3: v = (v + (v >> 4)) & m4 */
    mov %rax, %rcx
    shr $4, %rcx
    add %rcx, %rax
    and %r10, %rax

    /* Step 4: v = (v * h01) >> 56 */
    imul %r11, %rax
    shr $56, %rax

    /* Store counts[i] = v */
    mov %rax, (%rdx)

    /* Advance to next element */
    add $8, %rsi
    add $8, %rdx
    dec %rdi
    jnz .Lloop

.Lend:
    ret
.size popcount, .-popcount
