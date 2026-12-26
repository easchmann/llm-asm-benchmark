    .text
    .globl spark_flattening
    .type spark_flattening, @function

// void spark_flattening(long n, const double *q, double *flat)
// rdi = n, rsi = q, rdx = flat

spark_flattening:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp

    // We will loop over i = 0 .. n-1
    xorl    %eax, %eax                      // i = 0, use rax as index

.Lloop:
    cmpq    %rdi, %rax                      // if i >= n, exit
    jge     .Lend

    // For each i, loop over j = i-1, i, i+1
    // We'll compute min of three values.

    // j = i-1
    leaq    -1(%rax), %r8                   // j = i-1
    call    compute_flatten_for_j
    movsd   %xmm0, %xmm15                   // best = val

    // j = i
    movq    %rax, %r8
    call    compute_flatten_for_j
    minsd   %xmm0, %xmm15

    // j = i+1
    leaq    1(%rax), %r8
    call    compute_flatten_for_j
    minsd   %xmm0, %xmm15

    // store flat[i]
    movsd   %xmm15, (%rdx,%rax,8)

    incq    %rax
    jmp     .Lloop

.Lend:
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

// Helper: compute flattening for a single j, passed in r8.
// The value is returned in xmm0.
// We assume i is in rax and n is in rdi, q in rsi.
// Clobbers xmm0-14, rax, rcx, rdx, r9, r10, r11
compute_flatten_for_j:
    // Check if j is within the valid range [-3, n+2], which holds for guards.
    // Since n >=1 and i is in [0,n-1], j ranges from -1 to n, so j-2..j+2 may
    // access guard cells which are physically present.
    // We need to use 7 doubles per cell, offset = (j+3)*7 + v

    // Compute indices:
    // j-2, j-1, j, j+1, j+2
    leaq    -2(%r8), %rcx                   // j-2
    leaq    -1(%r8), %r9                    // j-1
    movq    %r8, %r10                       // j
    leaq    1(%r8), %r11                    // j+1
    leaq    2(%r8), %rdx                    // j+2

    // Load pressures: p[k] = q[7*(k+3) + 4]   (since pressure is index 4)
    // Calculate offsets: (k+3)*7*8 + 4*8

    // Let's precompute base for each cell:
    // Use r9..rdx as offsets
    // For each k, offset = (k+3)*7 + 4 (in doubles)

    // p_jm2
    leaq    (%rcx,%rcx,2), %rsi1            // 3*rcx
    leaq    (%rsi1,%rcx,4), %rsi1           // 7*rcx
    leaq    21(%rsi1), %rsi1                // +3*7
    leaq    4(%rsi1), %rsi1                 // +4 -> offset in doubles
    movsd   (%rsi,%rsi1,8), %xmm1           // p[j-2]

    // p_jm1
    leaq    (%r9,%r9,2), %rsi1
    leaq    (%rsi1,%r9,4), %rsi1
    leaq    21(%rsi1), %rsi1
    leaq    4(%rsi1), %rsi1
    movsd   (%rsi,%rsi1,8), %xmm2           // p[j-1]

    // p_j
    leaq    (%r10,%r10,2), %rsi1
    leaq    (%rsi1,%r10,4), %rsi1
    leaq    21(%rsi1), %rsi1
    leaq    4(%rsi1), %rsi1
    movsd   (%rsi,%rsi1,8), %xmm3           // p[j]

    // p_jp1
    leaq    (%r11,%r11,2), %rsi1
    leaq    (%rsi1,%r11,4), %rsi1
    leaq    21(%rsi1), %rsi1
    leaq    4(%rsi1), %rsi1
    movsd   (%rsi,%rsi1,8), %xmm4           // p[j+1]

    // p_jp2
    leaq    (%rdx,%rdx,2), %rsi1
    leaq    (%rsi1,%rdx,4), %rsi1
    leaq    21(%rsi1), %rsi1
    leaq    4(%rsi1), %rsi1
    movsd   (%rsi,%rsi1,8), %xmm5           // p[j+2]

    // d = |p[j+1] - p[j-1]|
    movsd   %xmm4, %xmm0
    subsd   %xmm2, %xmm0
    andpd   .Labs_mask(%rip), %xmm0         // d = abs(p[j+1]-p[j-1])

    // denom = |p[j+2] - p[j-2]|
    movsd   %xmm5, %xmm6
    subsd   %xmm1, %xmm6
    andpd   .Labs_mask(%rip), %xmm6
    // avoid div by zero: max(denom, 1e-99)
    movsd   .Ltiny(%rip), %xmm7
    maxsd   %xmm7, %xmm6
    // beta = d / denom
    divsd   %xmm6, %xmm0                   // beta

    // z = d / (gamma * p[j])
    // gamma is index 5 in cell
    leaq    (%r10,%r10,2), %rsi1
    leaq    (%rsi1,%r10,4), %rsi1
    leaq    21(%rsi1), %rsi1
    leaq    5(%rsi1), %rsi1
    movsd   (%rsi,%rsi1,8), %xmm6           // gamma[j]
    mulsd   %xmm3, %xmm6                    // gamma*p[j]
    movsd   %xmm0, %xmm8                    // save beta for later
    // compute z = d/(gamma*p)
    movsd   %xmm0, %xmm1                    // d
    divsd   %xmm6, %xmm1                    // z

    // Check x-velocities: if vx[j+1] < vx[j-1] then compute two formulas
    // vx is index 1
    // vx[j+1]
    leaq    (%r11,%r11,2), %rsi1
    leaq    (%rsi1,%r11,4), %rsi1
    leaq    21(%rsi1), %rsi1
    leaq    1(%rsi1), %rsi1
    movsd   (%rsi,%rsi1,8), %xmm2
    // vx[j-1]
    leaq    (%r9,%r9,2), %rsi1
    leaq    (%rsi1,%r9,4), %rsi1
    leaq    21(%rsi1), %rsi1
    leaq    1(%rsi1), %rsi1
    movsd   (%rsi,%rsi1,8), %xmm3
    ucomisd %xmm3, %xmm2
    jae     .Lval_set_one               // if vx[j+1] >= vx[j-1], value = 1.0

    // Compute first: (0.85 - beta) / (0.85 - 0.75) = (0.85 - beta) / 0.10
    movsd   .Lc085(%rip), %xmm4
    subsd   %xmm8, %xmm4                // 0.85 - beta
    mulsd   .Lten(%rip), %xmm4          // *10
    // clamp to 0..1
    xorps   %xmm5, %xmm5
    maxsd   %xmm5, %xmm4
    movsd   .Lone(%rip), %xmm5
    minsd   %xmm5, %xmm4                // val1

    // Compute second: (0.75 - z) / (0.75 - 0.25) = (0.75 - z) / 0.50
    movsd   .Lc075(%rip), %xmm6
    subsd   %xmm1, %xmm6                // 0.75 - z
    addpd   %xmm6, %xmm6                // *2
    // cap at 1 (no lower clamp per spec: "capped at 1")
    minsd   .Lone(%rip), %xmm6          // val2

    // result = max(val1, val2)
    maxsd   %xmm6, %xmm4
    movsd   %xmm4, %xmm0
    ret

.Lval_set_one:
    movsd   .Lone(%rip), %xmm0
    ret

    .section .rodata
.Labs_mask:
    .quad 0x7fffffffffffffff
    .quad 0
.Ltiny:
    .double 1e-99
.Lc085:
    .double 0.85
.Lc075:
    .double 0.75
.Lten:
    .double 10.0
.Lone:
    .double 1.0
    .text
    .size spark_flattening, .-spark_flattening
