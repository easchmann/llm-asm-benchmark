    .globl trmv
    .type trmv, @function

trmv:
    test rdi, rdi
    jle .Ldone

    /* rdi = n */
    /* rsi = L, rdx = x, rcx = y */
    
    /* We'll iterate i from 0 to n-1 */
    /* Use rcx for y pointer and advance it, use rsi for L row and advance it */
    
    xor r8d, r8d               /* r8 = i = 0 */
    mov r9, rdi                /* r9 = n, loop bound */

.Louter:
    /* i is in r8, L row pointer is rsi, x is rdx, y element is rcx */
    
    /* r10 = i + 1 = r8 + 1 */
    lea r10, [r8 + 1]
    
    /* r11 = r10 & -4 */
    mov r11, r10
    and r11, -4

    /* Vector part: j = 0, 4, ..., r11-4 */
    xor rax, rax               /* rax = j */
    vzeroall ymm0              /* ymm0 = 0 */

.Lvec:
    cmp rax, r11
    jae .Lvec_end
    vmulpd ymm1, YMMWORD PTR [rsi + rax*8], YMMWORD PTR [rdx + rax*8]
    vaddpd ymm0, ymm0, ymm1
    add rax, 4
    jmp .Lvec

.Lvec_end:
    /* Reduce ymm0 to scalar */
    vextractf128 xmm1, ymm0, 1
    vaddpd xmm0, xmm0, xmm1
    vshufpd xmm1, xmm0, xmm0, 1
    vaddsd xmm0, xmm0, xmm1

    /* Scalar tail: j = r11, r11+1, ..., i */
    mov rax, r11
.Lscalar:
    cmp rax, r8
    ja .Lscalar_end
    vmulsd xmm2, QWORD PTR [rsi + rax*8], QWORD PTR [rdx + rax*8]
    vaddsd xmm0, xmm0, xmm2
    inc rax
    jmp .Lscalar

.Lscalar_end:
    vmovsd QWORD PTR [rcx], xmm0

    /* Advance pointers */
    add rcx, 8
    /* rsi += 8 * n */
    lea rax, [rdi*8]
    add rsi, rax

    inc r8
    cmp r8, r9
    jb .Louter

.Ldone:
    vzeroupper
    ret

    .size trmv, .-trmv
